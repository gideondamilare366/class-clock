import { readdirSync, readFileSync, statSync } from "node:fs";
import { join, resolve, relative } from "node:path";
import { fileURLToPath } from "node:url";

const repositoryRoot = resolve(fileURLToPath(new URL("../..", import.meta.url)));
const roots = [
  "src",
  "admin-panel/src",
  "public",
  "admin-panel/public",
  ".next/static",
  "admin-panel/.next/static",
].map((path) => join(repositoryRoot, path));

const extensions = new Set([".js", ".mjs", ".cjs", ".ts", ".tsx", ".jsx", ".json", ".html", ".css", ".map", ".svg", ".txt"]);
const findings = [];

function inspect(file) {
  const source = readFileSync(file, "utf8");
  const path = relative(repositoryRoot, file);
  const checks = [
    [/-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----/, "private key material"],
    [/\b(?:sb_secret_[A-Za-z0-9_-]{12,}|sk-[A-Za-z0-9_-]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|xox[baprs]-[A-Za-z0-9-]{15,})\b/, "credential-like token"],
    [/\bSUPABASE_SERVICE_ROLE_KEY\b/, "service-role credential reference"],
    [/\bNEXT_PUBLIC_[A-Z0-9_]*(?:SECRET|SERVICE_ROLE|PRIVATE|TOKEN|PASSWORD|API_KEY)\b/i, "secret-like NEXT_PUBLIC variable"],
  ];

  for (const [pattern, label] of checks) {
    if (pattern.test(source)) findings.push({ path, label });
  }

  const jwtPattern = /eyJ[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{10,}/g;
  for (const match of source.matchAll(jwtPattern)) {
    try {
      const payload = JSON.parse(Buffer.from(match[0].split(".")[1], "base64url").toString("utf8"));
      if (payload.role === "service_role") findings.push({ path, label: "Supabase service-role JWT" });
    } catch {
      // Non-decodable token-like strings are not treated as valid JWTs.
    }
  }
}

function walk(directory) {
  if (!statExists(directory)) return;
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    const path = join(directory, entry.name);
    if (entry.isDirectory()) walk(path);
    else if (entry.isFile() && extensions.has(path.slice(path.lastIndexOf(".")))) inspect(path);
  }
}

function statExists(path) {
  try { return statSync(path).isDirectory(); } catch { return false; }
}

for (const root of roots) walk(root);

if (findings.length) {
  for (const finding of findings) process.stderr.write(`Potential frontend secret in ${finding.path}: ${finding.label}\n`);
  process.exitCode = 1;
} else {
  process.stdout.write("Frontend source and generated static assets contain no detected privileged secrets.\n");
}
