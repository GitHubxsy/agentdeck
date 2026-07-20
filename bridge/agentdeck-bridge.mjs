#!/usr/bin/env node

import { createServer } from "node:http";
import { spawn } from "node:child_process";
import { createInterface } from "node:readline";
import { randomUUID, timingSafeEqual } from "node:crypto";
import { stat } from "node:fs/promises";
import path from "node:path";

const host = process.env.AGENTDECK_BRIDGE_HOST ?? "127.0.0.1";
const port = Number(process.env.AGENTDECK_BRIDGE_PORT ?? "8765");
const token = process.env.AGENTDECK_BRIDGE_TOKEN ?? "agentdeck-local-dev";
const defaultWorkspace = path.resolve(process.env.AGENTDECK_WORKSPACE ?? process.cwd());
const isLoopback = host === "127.0.0.1" || host === "localhost" || host === "::1";

if (!isLoopback && !process.env.AGENTDECK_BRIDGE_TOKEN) {
  throw new Error("AGENTDECK_BRIDGE_TOKEN is required for non-loopback listeners.");
}

class CodexAppServer {
  constructor() {
    this.nextId = 1;
    this.pending = new Map();
    this.notificationHandler = () => {};
    this.serverRequestHandler = () => {};
    this.process = null;
  }

  async start() {
    this.process = spawn("codex", ["app-server", "--stdio"], {
      cwd: defaultWorkspace,
      env: process.env,
      stdio: ["pipe", "pipe", "pipe"],
    });

    this.process.on("exit", (code, signal) => {
      const error = new Error(`codex app-server exited (${code ?? signal})`);
      for (const { reject } of this.pending.values()) reject(error);
      this.pending.clear();
    });

    this.process.stderr.setEncoding("utf8");
    this.process.stderr.on("data", chunk => process.stderr.write(`[codex] ${chunk}`));

    const lines = createInterface({ input: this.process.stdout });
    lines.on("line", line => this.receive(line));

    await this.request("initialize", {
      clientInfo: { name: "agentdeck_bridge", title: "AgentDeck Bridge", version: "0.1.0" },
      capabilities: { experimentalApi: false },
    });
    this.notify("initialized", {});
  }

  receive(line) {
    let message;
    try {
      message = JSON.parse(line);
    } catch {
      process.stderr.write(`[bridge] Invalid JSON from app-server: ${line}\n`);
      return;
    }

    if (message.id !== undefined && message.method) {
      this.serverRequestHandler(message);
      return;
    }

    if (message.id !== undefined) {
      const pending = this.pending.get(message.id);
      if (!pending) return;
      this.pending.delete(message.id);
      clearTimeout(pending.timer);
      if (message.error) pending.reject(new Error(message.error.message ?? "Codex request failed"));
      else pending.resolve(message.result);
      return;
    }

    if (message.method) this.notificationHandler(message);
  }

  request(method, params, timeoutMs = 30_000) {
    const id = this.nextId++;
    const timer = setTimeout(() => {
      const pending = this.pending.get(id);
      if (!pending) return;
      this.pending.delete(id);
      pending.reject(new Error(`${method} timed out`));
    }, timeoutMs);

    const promise = new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject, timer });
    });
    this.send({ method, id, params });
    return promise;
  }

  respond(id, result) {
    this.send({ id, result });
  }

  notify(method, params) {
    this.send({ method, params });
  }

  send(message) {
    if (!this.process?.stdin.writable) throw new Error("Codex app-server is unavailable");
    this.process.stdin.write(`${JSON.stringify(message)}\n`);
  }

  get alive() {
    return Boolean(this.process && this.process.exitCode === null);
  }
}

class TaskManager {
  constructor(appServer) {
    this.appServer = appServer;
    this.tasks = new Map();
    appServer.notificationHandler = message => this.onNotification(message);
    appServer.serverRequestHandler = message => this.onServerRequest(message);
  }

  async startTask({ prompt, effort, workspace }) {
    const cwd = await this.resolveWorkspace(workspace);
    const task = {
      id: randomUUID(),
      threadId: null,
      turnId: null,
      prompt,
      workspace: cwd,
      effort: normalizeEffort(effort),
      status: "thinking",
      progress: 0.05,
      message: "Starting Codex thread",
      approval: null,
      error: null,
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
    };
    this.tasks.set(task.id, task);

    try {
      const started = await this.appServer.request("thread/start", {
        cwd,
        approvalPolicy: "on-request",
        approvalsReviewer: "user",
        sandbox: "workspace-write",
      });
      task.threadId = started.thread.id;
      task.message = "Codex thread created";
      this.touch(task);

      const turn = await this.startTurn(task, prompt);
      task.turnId = turn.turn.id;
      task.message = "Codex is working";
      task.progress = 0.12;
      this.touch(task);
      return this.publicTask(task);
    } catch (error) {
      this.fail(task, error);
      throw error;
    }
  }

  async startTurn(task, prompt) {
    task.status = "thinking";
    task.approval = null;
    task.error = null;
    this.touch(task);
    return this.appServer.request("turn/start", {
      threadId: task.threadId,
      input: [{ type: "text", text: prompt }],
      cwd: task.workspace,
      effort: task.effort,
      approvalPolicy: "on-request",
    });
  }

  async retry(id) {
    const task = this.requireTask(id);
    const response = await this.startTurn(task, task.prompt);
    task.turnId = response.turn.id;
    task.message = "Codex is retrying";
    task.progress = 0.12;
    this.touch(task);
    return this.publicTask(task);
  }

  async runSkill(id, skill) {
    const task = this.requireTask(id);
    const prompts = {
      explain: "Explain the current implementation and identify important design decisions.",
      test: "Run the relevant tests. Fix failures that are caused by the current implementation.",
      document: "Improve the relevant project documentation for the current implementation.",
      refactor: "Refactor the current implementation for clarity and maintainability without changing behavior.",
    };
    const prompt = prompts[skill];
    if (!prompt) throw httpError(400, "Unknown skill");
    const response = await this.startTurn(task, prompt);
    task.turnId = response.turn.id;
    task.message = `${skill} skill is running`;
    task.progress = 0.15;
    this.touch(task);
    return this.publicTask(task);
  }

  decide(id, accepted) {
    const task = this.requireTask(id);
    if (!task.approval) throw httpError(409, "This task has no pending approval");
    const { requestId, method } = task.approval;
    if (method !== "item/commandExecution/requestApproval" && method !== "item/fileChange/requestApproval") {
      throw httpError(409, `Unsupported approval type: ${method}`);
    }
    this.appServer.respond(requestId, { decision: accepted ? "accept" : "decline" });
    task.approval = null;
    task.status = "thinking";
    task.message = accepted ? "Approval sent to Codex" : "Request declined";
    task.progress = Math.max(task.progress, 0.65);
    this.touch(task);
    return this.publicTask(task);
  }

  onServerRequest(message) {
    const params = message.params ?? {};
    const task = this.findByThread(params.threadId);
    if (!task) {
      this.appServer.respond(message.id, { decision: "decline" });
      return;
    }

    if (message.method !== "item/commandExecution/requestApproval" && message.method !== "item/fileChange/requestApproval") {
      task.status = "error";
      task.error = `Unsupported approval: ${message.method}`;
      task.message = task.error;
      this.touch(task);
      return;
    }

    task.status = "needsInput";
    task.progress = Math.max(task.progress, 0.58);
    task.approval = {
      requestId: message.id,
      method: message.method,
      reason: params.reason ?? params.command ?? "Codex needs your approval",
      command: params.command ?? null,
    };
    task.message = task.approval.reason;
    this.touch(task);
  }

  onNotification({ method, params = {} }) {
    const task = this.findByThread(params.threadId);
    if (!task) return;

    if (method === "turn/started") {
      task.turnId = params.turn?.id ?? task.turnId;
      task.status = "thinking";
      task.progress = Math.max(task.progress, 0.12);
      task.message = "Codex is working";
    } else if (method === "item/started") {
      task.progress = Math.min(0.85, task.progress + 0.08);
      task.message = summarizeItem(params.item) ?? "Codex started a step";
    } else if (method === "item/completed") {
      task.progress = Math.min(0.92, task.progress + 0.08);
      task.message = summarizeItem(params.item) ?? "Codex completed a step";
    } else if (method === "item/agentMessage/delta") {
      const delta = params.delta;
      if (typeof delta === "string" && delta.trim()) task.message = delta.slice(-240);
    } else if (method === "turn/completed") {
      const status = params.turn?.status;
      if (status === "completed") {
        task.status = "complete";
        task.progress = 1;
        task.message = "Codex turn completed";
      } else if (status === "interrupted") {
        task.status = "idle";
        task.message = "Codex turn interrupted";
      } else {
        task.status = "error";
        task.error = params.turn?.error?.message ?? `Turn ended: ${status ?? "unknown"}`;
        task.message = task.error;
      }
      task.approval = null;
    } else if (method === "error") {
      task.status = "error";
      task.error = params.error?.message ?? params.message ?? "Codex error";
      task.message = task.error;
    } else {
      return;
    }
    this.touch(task);
  }

  get(id) {
    return this.publicTask(this.requireTask(id));
  }

  list() {
    return [...this.tasks.values()].map(task => this.publicTask(task));
  }

  findByThread(threadId) {
    if (!threadId) return null;
    return [...this.tasks.values()].find(task => task.threadId === threadId) ?? null;
  }

  requireTask(id) {
    const task = this.tasks.get(id);
    if (!task) throw httpError(404, "Task not found");
    return task;
  }

  async resolveWorkspace(candidate) {
    const value = path.resolve(candidate || defaultWorkspace);
    const info = await stat(value).catch(() => null);
    if (!info?.isDirectory()) throw httpError(400, `Workspace is not a directory: ${value}`);
    return value;
  }

  fail(task, error) {
    task.status = "error";
    task.error = error.message;
    task.message = error.message;
    this.touch(task);
  }

  touch(task) {
    task.updatedAt = new Date().toISOString();
  }

  publicTask(task) {
    const { requestId, ...approval } = task.approval ?? {};
    return { ...task, approval: task.approval ? approval : null };
  }
}

function normalizeEffort(value) {
  return ({ quick: "low", balanced: "medium", deep: "high", maximum: "xhigh" })[value] ?? "medium";
}

function summarizeItem(item) {
  if (!item || typeof item !== "object") return null;
  return item.command ?? item.text ?? item.name ?? item.type ?? null;
}

function httpError(status, message) {
  const error = new Error(message);
  error.status = status;
  return error;
}

function authorized(request) {
  const value = request.headers.authorization?.replace(/^Bearer\s+/i, "") ?? "";
  const expected = Buffer.from(token);
  const actual = Buffer.from(value);
  return expected.length === actual.length && timingSafeEqual(expected, actual);
}

async function readJSON(request) {
  const chunks = [];
  let size = 0;
  for await (const chunk of request) {
    size += chunk.length;
    if (size > 1_000_000) throw httpError(413, "Request body is too large");
    chunks.push(chunk);
  }
  if (!chunks.length) return {};
  try {
    return JSON.parse(Buffer.concat(chunks).toString("utf8"));
  } catch {
    throw httpError(400, "Invalid JSON body");
  }
}

function sendJSON(response, status, value) {
  const body = JSON.stringify(value);
  response.writeHead(status, {
    "content-type": "application/json; charset=utf-8",
    "content-length": Buffer.byteLength(body),
    "cache-control": "no-store",
  });
  response.end(body);
}

const appServer = new CodexAppServer();
const manager = new TaskManager(appServer);
await appServer.start();

const server = createServer(async (request, response) => {
  try {
    if (!authorized(request)) return sendJSON(response, 401, { error: "Unauthorized" });
    const url = new URL(request.url, `http://${request.headers.host ?? "localhost"}`);

    if (request.method === "GET" && url.pathname === "/v1/health") {
      return sendJSON(response, 200, {
        status: appServer.alive ? "connected" : "disconnected",
        codex: "app-server",
        workspace: defaultWorkspace,
      });
    }
    if (request.method === "GET" && url.pathname === "/v1/tasks") {
      return sendJSON(response, 200, { tasks: manager.list() });
    }
    if (request.method === "POST" && url.pathname === "/v1/tasks") {
      const body = await readJSON(request);
      if (typeof body.prompt !== "string" || !body.prompt.trim()) throw httpError(400, "prompt is required");
      return sendJSON(response, 201, await manager.startTask({ ...body, prompt: body.prompt.trim() }));
    }

    const match = url.pathname.match(/^\/v1\/tasks\/([^/]+)(?:\/(approve|reject|retry|skill))?$/);
    if (match) {
      const id = decodeURIComponent(match[1]);
      const action = match[2];
      if (request.method === "GET" && !action) return sendJSON(response, 200, manager.get(id));
      if (request.method === "POST" && action === "approve") return sendJSON(response, 200, manager.decide(id, true));
      if (request.method === "POST" && action === "reject") return sendJSON(response, 200, manager.decide(id, false));
      if (request.method === "POST" && action === "retry") return sendJSON(response, 200, await manager.retry(id));
      if (request.method === "POST" && action === "skill") {
        const body = await readJSON(request);
        return sendJSON(response, 200, await manager.runSkill(id, body.skill));
      }
    }
    sendJSON(response, 404, { error: "Not found" });
  } catch (error) {
    sendJSON(response, error.status ?? 500, { error: error.message ?? "Bridge error" });
  }
});

server.listen(port, host, () => {
  process.stdout.write(`AgentDeck Bridge listening on http://${host}:${port}\n`);
  process.stdout.write(`Workspace: ${defaultWorkspace}\n`);
  if (isLoopback && !process.env.AGENTDECK_BRIDGE_TOKEN) {
    process.stdout.write("Token: agentdeck-local-dev (localhost development only)\n");
  }
});

function shutdown() {
  server.close();
  appServer.process?.kill("SIGTERM");
}

process.on("SIGINT", shutdown);
process.on("SIGTERM", shutdown);
