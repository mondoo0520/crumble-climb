// Studio -> src/ export, step 2 of 2.
// Usage: node tools/pull.js <runId> [--force] [--dry]
// Reads the lines that tools/studio_export.luau printed into the Studio log and writes each script
// to src/<instance path> (ModuleScript = .luau, Script = .server.luau, LocalScript = .client.luau).
// A local file with uncommitted git changes that differs from Studio is NOT overwritten unless --force
// (that is how locally written, not yet pushed modules stay safe). --dry only reports.
const fs = require("fs");
const path = require("path");
const { execSync } = require("child_process");

const args = process.argv.slice(2);
const runId = args.find((a) => !a.startsWith("--"));
const force = args.includes("--force");
const dry = args.includes("--dry");
if (!runId) {
	console.error("usage: node tools/pull.js <runId> [--force] [--dry]");
	process.exit(2);
}

const root = path.resolve(__dirname, "..");
const logDir = path.join(process.env.LOCALAPPDATA || "", "Roblox", "logs");
const marker = `@@WTX|${runId}|`;
const EXT = { ModuleScript: ".luau", Script: ".server.luau", LocalScript: ".client.luau" };

// Newest logs first; stop at the first one that holds this run.
const logs = fs
	.readdirSync(logDir)
	.filter((f) => f.endsWith(".log"))
	.map((f) => ({ f, t: fs.statSync(path.join(logDir, f)).mtimeMs }))
	.sort((a, b) => b.t - a.t);

let lines = [];
for (const { f } of logs.slice(0, 12)) {
	const text = fs.readFileSync(path.join(logDir, f), "utf8");
	if (text.includes(marker)) {
		lines = text.split(/\r?\n/).filter((l) => l.includes(marker));
		break;
	}
}
if (lines.length === 0) {
	console.error(`run ${runId} not found in the newest Studio logs`);
	process.exit(1);
}

const files = new Map();
let expected = -1;
for (const line of lines) {
	const fields = line.slice(line.indexOf(marker) + marker.length).split("|");
	if (fields[0] === "END") {
		expected = Number(fields[1]);
		continue;
	}
	const [p, className, i, n, data] = fields;
	if (!files.has(p)) files.set(p, { className, n: Number(n), chunks: new Map() });
	files.get(p).chunks.set(Number(i), data || "");
}
if (expected !== files.size) {
	console.error(`incomplete export: END says ${expected}, log has ${files.size} scripts`);
	process.exit(1);
}

// Files git sees as modified or untracked under src/.
const dirty = new Set(
	execSync("git status --porcelain --untracked-files=all -- src", { cwd: root, encoding: "utf8" })
		.split("\n")
		.filter(Boolean)
		.map((l) => l.slice(3).trim().replace(/^"|"$/g, ""))
);

const report = { created: [], updated: [], same: 0, conflict: [] };
for (const [p, info] of files) {
	if (info.chunks.size !== info.n || !EXT[info.className]) {
		console.error(`incomplete or unknown script: ${p} (${info.chunks.size}/${info.n}, ${info.className})`);
		process.exit(1);
	}
	let hex = "";
	for (let i = 1; i <= info.n; i++) hex += info.chunks.get(i);
	const source = Buffer.from(hex, "hex").toString("utf8").replace(/\r\n/g, "\n");
	const rel = path.posix.join("src", p + EXT[info.className]);
	const full = path.join(root, rel);
	const local = fs.existsSync(full) ? fs.readFileSync(full, "utf8").replace(/\r\n/g, "\n") : null;
	if (local === source) {
		report.same++;
	} else if (local !== null && dirty.has(rel) && !force) {
		report.conflict.push(rel);
	} else {
		(local === null ? report.created : report.updated).push(rel);
		if (!dry) {
			fs.mkdirSync(path.dirname(full), { recursive: true });
			fs.writeFileSync(full, source);
		}
	}
}

// Scripts that exist locally but not in Studio.
const localOnly = [];
(function walk(dir) {
	if (!fs.existsSync(dir)) return;
	for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
		const full = path.join(dir, e.name);
		if (e.isDirectory()) walk(full);
		else if (e.name.endsWith(".luau")) {
			const rel = path.relative(path.join(root, "src"), full).split(path.sep).join("/");
			const key = rel.replace(/\.(server|client)\.luau$/, "").replace(/\.luau$/, "");
			if (!files.has(key)) localOnly.push("src/" + rel);
		}
	}
})(path.join(root, "src"));

console.log(
	`${dry ? "[dry] " : ""}pull ${runId}: ${report.created.length} created, ${report.updated.length} updated, ` +
		`${report.same} same, ${report.conflict.length} conflicts, ${localOnly.length} only local`
);
for (const f of report.created) console.log("  + " + f);
for (const f of report.updated) console.log("  ~ " + f);
for (const f of report.conflict) console.log("  ! differs from Studio and has uncommitted local changes (kept local): " + f);
for (const f of localOnly) console.log("  ? not in Studio: " + f);
process.exit(report.conflict.length > 0 ? 3 : 0);
