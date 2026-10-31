import Anthropic from "@anthropic-ai/sdk";

const client = new Anthropic();

export const MODEL = process.env.CLAUDE_MODEL || "claude-opus-5-5";

const CATEGORIES = ["work", "meeting", "idea", "study", "life", "health", "other"];
const MOODS = ["positive", "neutral", "negative", "mixed"];

// Structured-output schema: every object needs `required` + `additionalProperties: false`.
const MEMO_SCHEMA = {
  type: "object",
  properties: {
    title: { type: "string", description: "不超过 20 个字的标题" },
    summary: { type: "string", description: "2-4 句话的摘要" },
    key_points: { type: "array", items: { type: "string" } },
    todos: {
      type: "array",
      items: {
        type: "object",
        properties: {
          text: { type: "string" },
          due: { type: ["string", "null"], description: "ISO 8601 日期，没有提到则为 null" },
          priority: { type: "string", enum: ["high", "medium", "low"] },
        },
        required: ["text", "due", "priority"],
        additionalProperties: false,
      },
    },
    people: { type: "array", items: { type: "string" } },
    tags: { type: "array", items: { type: "string" } },
    category: { type: "string", enum: CATEGORIES },
    mood: { type: "string", enum: MOODS },
    cleaned_transcript: {
      type: "string",
      description: "去掉口头禅、重复和识别错误后的通顺全文，分段",
    },
  },
  required: [
    "title",
    "summary",
    "key_points",
    "todos",
    "people",
    "tags",
    "category",
    "mood",
    "cleaned_transcript",
  ],
  additionalProperties: false,
};

const SYSTEM_PROMPT = `你负责整理用户在 Apple Watch 上录下的语音备忘。输入是语音识别得到的原始转写，可能有错字、断句错误和口头禅。

整理要求：
- 用转写所用的语言输出（中文转写就输出简体中文）。
- 只根据转写内容整理，不要编造转写里没有的信息。听不清或有歧义的地方保持原意，不要猜测。
- todos 只收录说话人明确要做、要跟进或答应别人的事情。相对日期（"明天"、"下周一"）按录音时间换算成具体日期。
- tags 给 1-5 个简短标签，方便以后统计和检索。
- 录音很短或没有实质内容时，如实简短概括，key_points 和 todos 可以为空。`;

export async function organizeMemo({ transcript, recordedAt, durationSec, locale }) {
  const context = [
    `录音时间：${recordedAt || new Date().toISOString()}`,
    durationSec ? `录音时长：${Math.round(durationSec)} 秒` : null,
    locale ? `识别语言：${locale}` : null,
  ]
    .filter(Boolean)
    .join("\n");

  const response = await client.beta.messages.create({
    model: MODEL,
    max_tokens: 16000,
    betas: ["server-side-fallback-2026-07-01"],
    fallbacks: "default",
    output_config: {
      effort: "medium",
      format: { type: "json_schema", schema: MEMO_SCHEMA },
    },
    system: SYSTEM_PROMPT,
    messages: [
      {
        role: "user",
        content: `${context}\n\n<transcript>\n${transcript}\n</transcript>`,
      },
    ],
  });

  if (response.stop_reason === "refusal") {
    const err = new Error("模型拒绝处理这段内容");
    err.status = 422;
    throw err;
  }
  if (response.stop_reason === "max_tokens") {
    const err = new Error("转写太长，输出被截断");
    err.status = 413;
    throw err;
  }

  const text = response.content
    .filter((block) => block.type === "text")
    .map((block) => block.text)
    .join("");

  return {
    ...JSON.parse(text),
    model: response.model,
    usage: {
      input_tokens: response.usage.input_tokens,
      output_tokens: response.usage.output_tokens,
    },
  };
}
