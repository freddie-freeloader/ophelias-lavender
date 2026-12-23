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
  /** TODO keyword: "TODO", "DOING" or "DONE", or null when there is none. */
  readonly keyword: string | null;
  /** The title text, without stars, keyword or tags. */
  readonly title: string;
  /** The body text under the headline, with its line breaks kept. */
  readonly description: string;
  /** Tags on the headline, without the colons. */
  readonly tags: readonly string[];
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
      const headline = splitKeyword(title?.keyword ?? null, title?.raw ?? "");
      out.push({
        level: child.level ?? title?.level ?? 1,
        keyword: headline.keyword,
        title: headline.title,
        description: section === undefined ? "" : bodyText(section),
        tags: title?.tags ?? [],
      });
    }
    // Headlines nest inside their parent's children, so keep walking.
    collectHeadlines(child, out);
  }
}

/**
 * orgize only knows the TODO keywords it is configured with, which are TODO and
 * DONE here. DOING is read from the start of the title text instead, so the
 * outline's three keywords all survive an import.
 */
function splitKeyword(keyword: string | null, raw: string): { keyword: string | null; title: string } {
  if (keyword !== null) {
    return { keyword, title: raw };
  }
  const match = /^(TODO|DOING|DONE)(?:\s+|$)/.exec(raw);
  if (match === null) {
    return { keyword: null, title: raw };
  }
  return { keyword: match[1] ?? null, title: raw.slice(match[0].length) };
}

/**
 * The text of a section, with its line breaks kept and the spaces at the
 * start and end of each line trimmed.
 */
function bodyText(node: JsonNode): string {
  return collectText(node)
    .split("\n")
    .map((line) => line.trim())
    .join("\n")
    .trim();
}

function collectText(node: JsonNode): string {
  if (node.type === "text") {
    return node.value ?? "";
  }
  // Inline markup splits a line into several children; the line breaks are in the text values.
  const inner = (node.children ?? []).map(collectText).join("");
  // Each paragraph ends its line, so two paragraphs do not run together.
  return node.type === "paragraph" ? inner + "\n" : inner;
}
