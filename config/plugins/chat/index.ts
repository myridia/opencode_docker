import { Model, Plugin, Provider } from "@opencode/plugin"

const PROVIDER_ID = "chat"
const DEFAULT_BASE_URL = "https://chat.salamander-jewelry.net/v1"
const DEFAULT_MODEL = "qwen3.6-colibri"
const DEFAULT_CONTEXT = 262144
const DEFAULT_OUTPUT = 8192
const DISCOVERY_TIMEOUT_MS = 3000

type ModelLimit = { context: number; output: number }
type Discovered = { id: string; limit: ModelLimit }

function normalizeBaseURL(value: string): string {
  const trimmed = value.trim().replace(/\/+$/, "")
  return trimmed.endsWith("/v1") ? trimmed : `${trimmed}/v1`
}

function positiveInteger(value: unknown): number | undefined {
  return typeof value === "number" && Number.isInteger(value) && value > 0 ? value : undefined
}

async function discover(baseURL: string, apiKey?: string): Promise<Discovered[]> {
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), DISCOVERY_TIMEOUT_MS)
  try {
    const headers: Record<string, string> = { accept: "application/json" }
    if (apiKey) headers.authorization = `Bearer ${apiKey}`
    const response = await fetch(`${baseURL}/models`, { headers, signal: controller.signal })
    if (!response.ok) return []
    const body = (await response.json()) as { data?: unknown }
    const data = Array.isArray(body?.data) ? body.data : []
    const seen = new Set<string>()
    const models: Discovered[] = []
    for (const entry of data) {
      if (!entry || typeof entry !== "object") continue
      const record = entry as Record<string, unknown>
      if (typeof record.id !== "string" || record.id === "" || seen.has(record.id)) continue
      seen.add(record.id)
      const context =
        positiveInteger(record.context_length) ??
        positiveInteger(record.max_model_len) ??
        DEFAULT_CONTEXT
      models.push({ id: record.id, limit: { context, output: Math.min(DEFAULT_OUTPUT, Math.floor(context / 4)) } })
    }
    return models
  } catch {
    return []
  } finally {
    clearTimeout(timer)
  }
}

export default Plugin.define({
  id: "chat.provider",
  async setup(ctx) {
    const options = (ctx.options ?? {}) as { baseURL?: string; apiKey?: string }
    const baseURL = normalizeBaseURL(options.baseURL ?? process.env.CHAT_BASE_URL ?? DEFAULT_BASE_URL)
    const apiKey = options.apiKey ?? process.env.CHAT_API_KEY

    const discovered = await discover(baseURL, apiKey)
    const entries: Discovered[] =
      discovered.length > 0
        ? discovered
        : [{ id: DEFAULT_MODEL, limit: { context: DEFAULT_CONTEXT, output: DEFAULT_OUTPUT } }]

    const providerID = Provider.ID.make(PROVIDER_ID)
    const models = entries.map((entry) => ({
      ...Model.Info.default(providerID, Model.ID.make(entry.id)),
      name: `${entry.id} (LAN)`,
      capabilities: { tools: true, input: ["text"], output: ["text"] },
      limit: entry.limit,
    }))

    await ctx.provider.transform((editor) => {
      const info = {
        ...Provider.Info.empty(providerID),
        name: "chat.salamander-jewelry.net",
        activation: "enabled" as const,
        package: "@opencode/ai/providers/openai-compatible",
        settings: { baseURL, ...(apiKey ? { apiKey } : {}) },
      }

      if (editor.get(PROVIDER_ID)) {
        editor.update(PROVIDER_ID, (provider) => {
          provider.name = info.name
          provider.activation = info.activation
          provider.package = info.package
          provider.settings = info.settings
        })
        editor.models.set(PROVIDER_ID, models)
      } else {
        editor.add({ info, models })
      }
    })
  },
})
