import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import test from "node:test";
import { CHANGELOG_PATH, parseChangelogJSON, readChangelogAtRef, validateChangelog } from "./release-changelog.mjs";

const cwd = new URL("../", import.meta.url);
const git = (...args) => execFileSync("git", args, { cwd, encoding: "utf8" }).trim();
const currentChangelog = parseChangelogJSON(readFileSync(new URL(`../${CHANGELOG_PATH}`, import.meta.url), "utf8"));

test("changelog preserves history against HEAD and the target branch merge base", () => {
  const refs = new Set(["HEAD"]);
  const baseRef = process.env.CHANGELOG_BASE_REF || git("merge-base", "HEAD", "origin/main");
  refs.add(baseRef);

  validateChangelog(currentChangelog, []);
  for (const ref of refs) {
    const baseline = readChangelogAtRef(cwd, ref);
    if (!baseline) continue;
    validateChangelog(currentChangelog, baseline);
  }
});

test("history guard rejects redating, copying, rewriting and stale read markers", () => {
  const old = {
    id: "2026-12-20-r1",
    date: "2026-12-20",
    title: "旧期",
    changes: [{ kind: "新增", text: "旧功能" }],
  };
  const next = {
    id: "2026-12-21-r1",
    date: "2026-12-21",
    title: "新期",
    changes: [{ kind: "新增", text: "新功能" }],
  };

  assert.doesNotThrow(() => validateChangelog([next, old], [old]));
  assert.throws(() => validateChangelog([{ ...old, id: next.id, date: next.date }], [old]), /不得删除或改日期/);
  assert.throws(() => validateChangelog([{ ...next, changes: old.changes }, old], [old]), /复制/);
  assert.throws(() => validateChangelog([next, { ...old, changes: [] }], [old]), /变更不能为空/);
  assert.throws(
    () => validateChangelog([next, { ...old, changes: [{ kind: "新增", text: "改写旧功能" }] }], [old]),
    /内容应保留/
  );
  assert.throws(() => validateChangelog([{ ...old, changes: next.changes }], [old]), /已读标识/);
  assert.doesNotThrow(() =>
    validateChangelog([{ ...old, id: "2026-12-20-r2", changes: [...old.changes, ...next.changes] }], [old])
  );
});
