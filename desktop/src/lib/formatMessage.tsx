import React from "react";

const TOKEN_RE =
  /(https?:\/\/[^\s<]+)|`([^`\n]+)`|\*([^*\n]+)\*|_([^_\n]+)_|~([^~\n]+)~/g;

export function renderFormattedMessage(
  text: string,
  onOpenUrl: (url: string) => void
): React.ReactNode {
  const nodes: React.ReactNode[] = [];
  let lastIdx = 0;
  let key = 0;
  TOKEN_RE.lastIndex = 0;

  let match: RegExpExecArray | null;
  while ((match = TOKEN_RE.exec(text)) !== null) {
    if (match.index > lastIdx) {
      nodes.push(text.slice(lastIdx, match.index));
    }

    const [full, url, code, bold, italic, strike] = match;
    if (url) {
      const cleanUrl = url.replace(/[),.!?:;]+$/, "");
      const trailing = url.slice(cleanUrl.length);
      nodes.push(
        <a
          key={key++}
          href={cleanUrl}
          onClick={(e) => {
            e.preventDefault();
            e.stopPropagation();
            onOpenUrl(cleanUrl);
          }}
          className="underline underline-offset-2 hover:opacity-80 cursor-pointer break-all"
        >
          {cleanUrl}
        </a>
      );
      if (trailing) nodes.push(trailing);
    } else if (code !== undefined) {
      nodes.push(
        <code
          key={key++}
          className="px-1 py-0.5 rounded bg-black/15 dark:bg-white/15 font-mono text-[0.9em]"
        >
          {code}
        </code>
      );
    } else if (bold !== undefined) {
      nodes.push(
        <strong key={key++} className="font-semibold">
          {bold}
        </strong>
      );
    } else if (italic !== undefined) {
      nodes.push(
        <em key={key++} className="italic">
          {italic}
        </em>
      );
    } else if (strike !== undefined) {
      nodes.push(
        <del key={key++} className="line-through opacity-80">
          {strike}
        </del>
      );
    } else {
      nodes.push(full);
    }

    lastIdx = match.index + full.length;
  }

  if (lastIdx === 0) return text;
  if (lastIdx < text.length) {
    nodes.push(text.slice(lastIdx));
  }
  return nodes;
}
