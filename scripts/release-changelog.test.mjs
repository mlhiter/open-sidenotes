import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, mkdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import test from "node:test";
import { CHANGELOG_PATH, generateChangelog, selectChanges } from "./release-changelog.mjs";

const change = (text) => ({ kind: "优化", text });
const edition = (date, texts, id = `${date}-r1`) => ({
  id,
  date,
  title: `更新 ${date}`,
  changes: texts.map(change),
});
const release = (tag, day, draft = false) => ({
  tag_name: tag,
  published_at: `2026-12-${day}T12:00:00Z`,
  draft,
});

function repository(t) {
  const cwd = mkdtempSync(join(tmpdir(), "open-sidenotes-release-changelog-"));
  t.after(() => rmSync(cwd, { recursive: true, force: true }));
  const git = (...args) => execFileSync("git", args, { cwd, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] }).trim();
  git("init", "-q");
  const snapshot = (tag, editions) => {
    if (editions !== null) {
      const target = join(cwd, CHANGELOG_PATH);
      mkdirSync(dirname(target), { recursive: true });
      writeFileSync(target, `${JSON.stringify(editions, null, 2)}\n`);
      git("add", CHANGELOG_PATH);
    }
    git(
      "-c", "user.name=Release Test",
      "-c", "user.email=release@example.com",
      "-c", "commit.gpgsign=false",
      "-c", "core.hooksPath=/dev/null",
      "commit", "-q", "--allow-empty", "-m", tag
    );
    git("-c", "tag.gpgSign=false", "-c", "tag.forceSignAnnotated=false", "tag", tag);
  };
  return {
    cwd,
    git,
    snapshot,
    generate: (tag, releases) =>
      generateChangelog({ cwd, tag, repository: "mlhiter/open-sidenotes", releases }),
  };
}

test("includes new editions and same-day additions without repeating existing text", () => {
  const previous = [edition("2026-12-20", ["old A", "old B"]), edition("2026-12-19", ["older"])];
  const current = [
    edition("2026-12-21", ["new day"]),
    edition("2026-12-20", ["old B", "same-day addition", "old A"], "2026-12-20-r2"),
    edition("2026-12-19", ["older"]),
  ];
  assert.deepEqual(
    selectChanges(current, previous).map((item) => item.changes.map((c) => c.text)),
    [["new day"], ["same-day addition"]]
  );
  assert.deepEqual(selectChanges([edition("2026-12-21", ["old A"])], previous), []);
});

test("first release includes only the newest curated edition", async (t) => {
  const repo = repository(t);
  repo.snapshot("v1.0.0", [edition("2026-12-21", ["latest change"]), edition("2026-12-20", ["old change"])]);
  const notes = await repo.generate("v1.0.0", []);
  assert.match(notes, /latest change/);
  assert.doesNotMatch(notes, /old change|\/compare\//);
});

test("compares tagged snapshots against the latest published ancestor and ignores drafts", async (t) => {
  const repo = repository(t);
  repo.snapshot("v1.0.0", [edition("2026-12-19", ["old"])]);
  repo.snapshot("v1.1.0-rc.1", [edition("2026-12-20", ["preview change"]), edition("2026-12-19", ["old"])]);
  repo.snapshot("v1.1.0", [
    edition("2026-12-21", ["release change"]),
    edition("2026-12-20", ["preview change"]),
    edition("2026-12-19", ["old"]),
  ]);
  writeFileSync(join(repo.cwd, CHANGELOG_PATH), "invalid uncommitted source");
  const releases = [release("v1.0.0", "01"), release("v1.1.0-rc.1", "02"), release("v1.1.0", "03", true)];
  const notes = await repo.generate("v1.1.0", releases);
  assert.match(notes, /release change/);
  assert.doesNotMatch(notes, /preview change|- 优化：old/);
  assert.match(notes, /compare\/v1\.1\.0-rc\.1\.\.\.v1\.1\.0/);
});

test("rerunning a release excludes itself and releases published afterwards", async (t) => {
  const repo = repository(t);
  repo.snapshot("v1.0.0", [edition("2026-12-20", ["old"])]);
  repo.snapshot("v1.1.0", [edition("2026-12-21", ["current"]), edition("2026-12-20", ["old"])]);
  repo.snapshot("v1.2.0", [edition("2026-12-22", ["future"])]);
  const notes = await repo.generate("v1.1.0", [
    release("v1.2.0", "03"),
    release("v1.1.0", "02"),
    release("v1.0.0", "01"),
  ]);
  assert.match(notes, /current/);
  assert.doesNotMatch(notes, /future|- 优化：old/);
  assert.match(notes, /compare\/v1\.0\.0\.\.\.v1\.1\.0/);
});

test("ignores published tags outside the target history and unpublished tags", async (t) => {
  const repo = repository(t);
  repo.snapshot("v1.0.0", [edition("2026-12-20", ["old"])]);
  repo.snapshot("v2.0.0", [edition("2026-12-21", ["other branch"])]);
  repo.git("checkout", "--detach", "v1.0.0");
  repo.snapshot("v1.0.1-rc.1", [edition("2026-12-21", ["not published"])]);
  repo.snapshot("v1.0.1", [edition("2026-12-21", ["not published", "new fix"]), edition("2026-12-20", ["old"])]);
  const notes = await repo.generate("v1.0.1", [release("v2.0.0", "02"), release("v1.0.0", "01")]);
  assert.match(notes, /not published/);
  assert.match(notes, /new fix/);
  assert.doesNotMatch(notes, /other branch/);
  assert.match(notes, /compare\/v1\.0\.0\.\.\.v1\.0\.1/);
});

test("no new curated changes produces an explicit empty update", async (t) => {
  const repo = repository(t);
  repo.snapshot("v1.0.0", [edition("2026-12-21", ["existing"])]);
  repo.snapshot("v1.0.1", [edition("2026-12-21", ["existing"], "2026-12-21-r2")]);
  const notes = await repo.generate("v1.0.1", [release("v1.0.0", "01")]);
  assert.match(notes, /本次没有新增更新日志条目/);
  assert.doesNotMatch(notes, /existing/);
});

test("a baseline predating the changelog includes only the latest edition", async (t) => {
  const repo = repository(t);
  repo.snapshot("v1.0.0", null);
  repo.snapshot("v1.1.0", [edition("2026-12-21", ["latest"]), edition("2026-12-20", ["history"])]);
  const notes = await repo.generate("v1.1.0", [release("v1.0.0", "01")]);
  assert.match(notes, /latest/);
  assert.doesNotMatch(notes, /history/);
});

test("missing history or an invalid current changelog fails instead of publishing everything", async (t) => {
  const repo = repository(t);
  repo.snapshot("v1.0.0", null);
  await assert.rejects(repo.generate("v1.0.0", []), /Missing.*changelog/);
  repo.snapshot("v1.1.0", [edition("2026-12-21", ["latest"])]);
  await assert.rejects(repo.generate("v1.1.0", [release("v0.9.0", "01")]));
  repo.snapshot("v1.2.0", []);
  await assert.rejects(repo.generate("v1.2.0", []), /Invalid changelog/);
});
