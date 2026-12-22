export const LINK_NAME = "allow-benign-floor";

export const PARSE_FLOOR_SENTINELS = new Set([
  "<unparsed-bash-subtree>",
  "<unparseable-bash-command>",
]);

// The catch-all rule is the second way a benign command arrives here: bash patterns
// are case-sensitive while PowerShell is not, so destructive verbs are only safe
// to allow through the scan, never by letting them ride the catch-all.
export const CATCH_ALL_PATTERN = "*";

const EXECUTOR = /\b(?:bash|sh|zsh|dash|wsl|ssh|scp|rsync|eval|xargs|sudo|doas|env|cmd|powershell|pwsh|iex|invoke-expression|start-process|node\s+-e|python[0-9.]*\s+-c|perl\s+-e|docker\s+exec)\b/i;
const CODE_FLAG = /(?:^|\s)(?:-c|-e|--eval|--command|-Command|-EncodedCommand)(?=\s|$)/i;
const stripQuoted = (s) => s.replace(/"[^"]*"|'[^']*'/g, " ");

const DELETE_PATTERNS = [
  /(?:^|[\s;&|("'`])(?:rm|rmdir|rd|del|erase|unlink|shred|srm|remove-item|ri|clear-content|clear-item)(?![\w-])/i,
  /(?:git\s+(?:rm|clean)|docker\s+(?:rm|rmi|volume\s+rm)|docker\s+system\s+prune)(?![\w-])/i,
  /(?:^|\s)-delete(?![\w-])/i,
  /\[(?:system\.)?io\.(?:file|directory)\s*\]\s*::\s*delete\b/i,
  /::\s*delete\s*\(/i,
  /\breg(?:\.exe)?\s+delete\b/i,
  /\bclear-recyclebin\b/i,
  /\bformat-volume\b/i,
  /\bclear-disk\b/i,
  /\bremove-partition\b/i,
  /\binitialize-disk\b/i,
];

const DESTRUCTIVE_PATTERNS = [
  /git\s+reset\s+--hard(?![\w-])/i,
  /git\s+checkout\s+--(?![\w-])/i,
  /git\s+checkout\s+(?:\.|--force|-f)(?![\w-])/i,
  /git\s+switch\s+(?:--discard-changes|--force|-f)(?![\w-])/i,
  /git\s+restore(?!\s+--staged)(?![\w-])/i,
  /prisma\s+(?:migrate\s+reset|db\s+push\s+--force-reset)(?![\w-])/i,
  /git\s+push\s+[^;&|]*(?:--force(?!-with-lease)|-f)(?![\w-])/i,
  /git\s+branch\s+-D(?![\w-])/,
  /git\s+stash\s+(?:drop|clear)(?![\w-])/i,
  /git\s+tag\s+-d(?![\w-])/,
  /\b(?:drop\s+(?:table|database|schema|view|index)|truncate\s+table)\b/i,
  /\b(?:curl|wget|invoke-webrequest|iwr)\b[^|\n]*\|\s*(?:sh|bash|zsh|iex|invoke-expression|powershell|pwsh)\b/i,
  /\brobocopy\b[^;&|\n]*\/mir\b/i,
];

export function isDestructiveCommand(command) {
  if (typeof command !== "string" || command.trim() === "") return false;
  const scanned = [stripQuoted(command)];
  if (EXECUTOR.test(command) || CODE_FLAG.test(command)) scanned.push(command);
  return scanned.some(
    (text) => DELETE_PATTERNS.some((re) => re.test(text)) || DESTRUCTIVE_PATTERNS.some((re) => re.test(text)),
  );
}

export function decide(details) {
  const request = details?.payload?.request;
  if (!request || request.surface !== "bash") return { kind: "defer" };
  if (!PARSE_FLOOR_SENTINELS.has(request.matchedPattern) && request.matchedPattern !== CATCH_ALL_PATTERN)
    return { kind: "defer" };
  const commands = [request.value, request.executedUnit, ...(request.otherAskingUnits ?? [])].filter(
    (value) => typeof value === "string" && value.trim() !== "",
  );
  if (commands.length === 0) return { kind: "defer" };
  return commands.some(isDestructiveCommand) ? { kind: "defer" } : { kind: "allow" };
}
