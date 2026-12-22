// Glue between the app and the orgize WASM build.
//
// orgize parses org-mode text; this module turns its tree into a flat list of
// headlines that match the outline in the app: level, TODO keyword, title,
// description (the body text under the headline), tags.
// The WASM bindings come from the generated `wasm/org_wasm.js` (see README).

import init, { Org } from "../wasm/org_wasm.js";

/** One org headline, flattened in document order. */
export interface Headline {
  /** Number of stars: 1 is top level. */
  readonly level: number;
  /** TODO keyword such as "TODO" or "DONE", or null when there is none. */
  readonly keyword: string | null;
  /** The title text, without stars, keyword or tags. */
  readonly title: string;
  /** The body text under the headline, with its line breaks turned into spaces. */
  readonly description: string;
  /** Tags on the headline, without the colons. */
  readonly tags: readonly string[];
  /** True when the keyword is "DONE". */
  readonly done: boolean;
}

/** The parts of orgize's JSON tree that this module reads. Everything else is ignored. */
interface JsonNode {
  readonly type: string;
  readonly level?: number;
  readonly keyword?: string | null;
  readonly raw?: string;
  readonly value?: string;
  readonly tags?: readonly string[];
  readonly children?: readonly JsonNode[];
}

let ready: Promise<void> | undefined;

/**
 * Load the WASM module once. Pass the URL of `org_wasm_bg.wasm` when it is not
 * next to the JS file. Calling it again returns the same promise.
 */
export function initOrgize(wasmUrl?: string | URL): Promise<void> {
  if (ready === undefined) {
    ready = init(wasmUrl === undefined ? undefined : { module_or_path: wasmUrl }).then(() => undefined);
  }
  return ready;
}

/**
 * Parse org text and return its headlines in document order.
 * Requires `initOrgize` to have finished.
 */
export function parseHeadlines(text: string): Headline[] {
  const org = Org.parse(text);
  try {
    const tree = org.toJson() as JsonNode;
    const headlines: Headline[] = [];
    collectHeadlines(tree, headlines);
    return headlines;
  } finally {
    org.free();
  }
}

function collectHeadlines(node: JsonNode, out: Headline[]): void {
  for (const child of node.children ?? []) {
    if (child.type === "headline") {
      const title = (child.children ?? []).find((c) => c.type === "title");
      const section = (child.children ?? []).find((c) => c.type === "section");
      const keyword = title?.keyword ?? null;
      out.push({
        level: child.level ?? title?.level ?? 1,
        keyword,
        title: title?.raw ?? "",
        description: section === undefined ? "" : bodyText(section),
        tags: title?.tags ?? [],
        done: keyword === "DONE",
      });
    }
    // Headlines nest inside their parent's children, so keep walking.
    collectHeadlines(child, out);
  }
}

/** The text of a section, paragraph by paragraph, on one line. */
function bodyText(node: JsonNode): string {
  return collectText(node).replace(/\s+/g, " ").trim();
}

function collectText(node: JsonNode): string {
  if (node.type === "text") {
    return node.value ?? "";
  }
  return (node.children ?? []).map(collectText).join(" ");
}
