import http from "node:http";
import crypto from "node:crypto";
import Anthropic from "@anthropic-ai/sdk";
import { organizeMemo, MODEL } from "./organize.js";

const PORT = Number(process.env.PORT || 8787);
const APP_TOKEN = process.env.APP_TOKEN;
const MAX_BODY_BYTES = 2 * 1024 * 1024;
const MAX_TRANSCRIPT_CHARS = 200_000;

if (!APP_TOKEN) {
  console.error("APP_TOKEN 未设置：手机端要用它来访问服务器。");
  process.exit(1);
}

function send(res, status, body) {
  res.writeHead(status, { "content-type": "application/json; charset=utf-8" });
  res.end(JSON.stringify(body));
}

function authorized(req) {
  const header = req.headers.authorization || "";
  const token = header.startsWith("Bearer ") ? header.slice(7) : "";
  const a = Buffer.from(token);
  const b = Buffer.from(APP_TOKEN);
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

async function readJson(req) {
  let size = 0;
  const chunks = [];
  for await (const chunk of req) {
    size += chunk.length;
    if (size > MAX_BODY_BYTES) {
      const err = new Error("请求体过大");
      err.status = 413;
      throw err;
    }
    chunks.push(chunk);
  }
  try {
    return JSON.parse(Buffer.concat(chunks).toString("utf8"));
  } catch {
    const err = new Error("请求体不是合法 JSON");
    err.status = 400;
    throw err;
  }
}

async function handleOrganize(req, res) {
  const body = await readJson(req);
  const transcript = typeof body.transcript === "string" ? body.transcript.trim() : "";
  if (!transcript) return send(res, 400, { error: "transcript 不能为空" });
  if (transcript.length > MAX_TRANSCRIPT_CHARS) return send(res, 413, { error: "转写过长" });

  const result = await organizeMemo({
    transcript,
    recordedAt: body.recordedAt,
    durationSec: body.durationSec,
    locale: body.locale,
  });
  send(res, 200, result);
}

const server = http.createServer(async (req, res) => {
  try {
    if (req.method === "GET" && req.url === "/health") {
      return send(res, 200, { ok: true, model: MODEL });
    }
    if (!authorized(req)) return send(res, 401, { error: "unauthorized" });
    if (req.method === "POST" && req.url === "/v1/organize") {
      return await handleOrganize(req, res);
    }
    send(res, 404, { error: "not found" });
  } catch (err) {
    if (err instanceof Anthropic.RateLimitError) {
      return send(res, 429, { error: "AI 服务繁忙，请稍后重试" });
    }
    if (err instanceof Anthropic.APIError) {
      console.error("Claude API error", err.status, err.message);
      return send(res, 502, { error: "AI 服务出错" });
    }
    const status = err.status || 500;
    if (status >= 500) console.error(err);
    send(res, status, { error: err.message || "server error" });
  }
});

server.listen(PORT, () => {
  console.log(`limbo voice server listening on :${PORT} (model ${MODEL})`);
});
