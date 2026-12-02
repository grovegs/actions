#!/usr/bin/env node
import { cpSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";

const [projectArgument, targetArgument] = process.argv.slice(2);

if (projectArgument === undefined || targetArgument === undefined) {
  console.error("Usage: sync_package_skills.mjs <unity-project> <skills-directory>");
  process.exit(1);
}

const project = resolve(projectArgument);
const target = resolve(targetArgument);
const marker = ".package-skill.json";

const directories = (path) =>
  existsSync(path) ? readdirSync(path, { withFileTypes: true }).filter((entry) => entry.isDirectory()).map((entry) => entry.name) : [];

const found = new Map();
const collect = (root, origin) => {
  for (const folder of directories(root)) {
    const manifestPath = join(root, folder, "package.json");
    if (!existsSync(manifestPath)) continue;
    const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
    const skillsRoot = join(root, folder, "Skills~");
    for (const skill of directories(skillsRoot)) {
      if (!existsSync(join(skillsRoot, skill, "SKILL.md"))) continue;
      if (found.has(skill)) continue;
      found.set(skill, { source: join(skillsRoot, skill), package: manifest.name, version: manifest.version, origin });
    }
  }
};

collect(join(project, "Packages"), "embedded");
collect(join(project, "Library", "PackageCache"), "cache");

const cacheAvailable = existsSync(join(project, "Library", "PackageCache"));
const installed = JSON.parse(readFileSync(join(project, "Packages", "manifest.json"), "utf8")).dependencies ?? {};
const installedVersion = (name) => {
  const reference = installed[name];
  if (reference === undefined) return undefined;
  const tag = /#v?([^#/]+)$/.exec(reference);
  return tag ? tag[1] : reference;
};
mkdirSync(target, { recursive: true });

for (const skill of directories(target)) {
  const markerPath = join(target, skill, marker);
  if (!existsSync(markerPath) || found.has(skill)) continue;
  const previous = JSON.parse(readFileSync(markerPath, "utf8"));
  if (previous.origin === "cache" && !cacheAvailable) {
    const version = installedVersion(previous.package);
    if (version === undefined) {
      console.error(`stale    ${skill}: copied from ${previous.package} ${previous.version}, which is no longer installed`);
      process.exitCode = 1;
    } else if (version !== previous.version) {
      console.error(`stale    ${skill}: copied from ${previous.package} ${previous.version}, but ${version} is installed`);
      process.exitCode = 1;
    } else {
      console.log(`checked  ${skill} (${previous.package} ${previous.version} is installed)`);
    }
    continue;
  }
  rmSync(join(target, skill), { recursive: true });
  console.log(`removed  ${skill} (${previous.package} no longer ships it)`);
}

for (const [skill, entry] of [...found].sort(([left], [right]) => left.localeCompare(right))) {
  const destination = join(target, skill);
  if (existsSync(destination) && !existsSync(join(destination, marker))) {
    console.error(`skipped  ${skill}: ${destination} exists and was not created by this script`);
    process.exitCode = 1;
    continue;
  }
  rmSync(destination, { recursive: true, force: true });
  cpSync(entry.source, destination, { recursive: true });
  writeFileSync(join(destination, marker), `${JSON.stringify({ package: entry.package, version: entry.version, origin: entry.origin }, null, 2)}\n`);
  console.log(`synced   ${skill} (${entry.package} ${entry.version}, ${entry.origin})`);
}

if (!cacheAvailable) console.log("No Library/PackageCache found, so only embedded packages were read and copies from installed packages were checked against Packages/manifest.json. Open the project in Unity once, then run this again to sync them.");
