import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { parseArgs } from "node:util";
import { pathToFileURL } from "node:url";

export const CHANGELOG_PATH = "open-sidenotes/Resources/changelog.json";
const versionTag = /^v\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$/;

function git(cwd, ...args) {
  return execFileSync("git", args, { cwd, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] }).trim();
}

export function parseChangelogJSON(source, label = CHANGELOG_PATH) {
  let changelog;
  try {
    changelog = JSON.parse(source);
  } catch (error) {
    throw new Error(`Invalid JSON in ${label}: ${error.message}`);
  }
  if (
    !Array.isArray(changelog) ||
    !changelog.length ||
    changelog.some(
      (edition) =>
        !edition ||
        typeof edition.id !== "string" ||
        typeof edition.date !== "string" ||
        typeof edition.title !== "string" ||
        !Array.isArray(edition.changes) ||
        !edition.changes.length ||
        edition.changes.some(
          (change) =>
            !change ||
            typeof change.kind !== "string" ||
            typeof change.text !== "string"
        )
    )
  ) {
    throw new Error(`Invalid changelog at ${label}`);
  }
  return changelog;
}

export function validateChangelog(entries, baseline = []) {
  assert.ok(Array.isArray(entries) && entries.length > 0, "更新日志不能为空");
  const texts = new Set();
  const ids = new Set();
  entries.forEach((entry, index) => {
    assert.match(entry.date, /^\d{4}-\d{2}-\d{2}$/, `日期格式无效：${entry.date}`);
    assert.equal(new Date(entry.date).toISOString().slice(0, 10), entry.date, `无效日期：${entry.date}`);
    assert.ok(entry.id.startsWith(entry.date), "id 日期必须与期次一致");
    assert.ok(!ids.has(entry.id), "期次 id 不得重复");
    ids.add(entry.id);
    assert.ok(typeof entry.title === "string" && entry.title.trim().length > 0, `期次 ${entry.id} 标题不能为空`);
    assert.ok(Array.isArray(entry.changes) && entry.changes.length > 0, `期次 ${entry.id} 变更不能为空`);
    if (index > 0) {
      assert.ok(entries[index - 1].date > entry.date, "日期必须严格倒序，每天一期");
    }
    for (const change of entry.changes) {
      assert.ok(typeof change.kind === "string" && change.kind.trim().length > 0, "变更类型不能为空");
      assert.ok(typeof change.text === "string" && change.text.trim().length > 0, "变更内容不能为空");
      assert.ok(!texts.has(change.text), "不得把历史内容复制到新一期");
      texts.add(change.text);
    }
  });
  for (const old of baseline) {
    const current = entries.find((entry) => entry.date === old.date);
    assert.ok(current, `历史期 ${old.date} 不得删除或改日期`);
    const content = (entry) => JSON.stringify({ title: entry.title, changes: entry.changes });
    if (old.date < entries[0].date) {
      assert.equal(current.id, old.id, `历史期 ${old.date} 的 id 应保留`);
      assert.equal(content(current), content(old), `历史期 ${old.date} 的内容应保留`);
    } else if (content(current) !== content(old)) {
      assert.notEqual(current.id, old.id, "当期内容变化必须更新已读标识");
    }
  }
}

export function readChangelogAtRef(cwd, ref) {
  if (!git(cwd, "ls-tree", "--name-only", ref, "--", CHANGELOG_PATH)) return null;
  const source = git(cwd, "show", `${ref}:${CHANGELOG_PATH}`);
  return parseChangelogJSON(source, `${ref}:${CHANGELOG_PATH}`);
}

export function selectChanges(current, previous) {
  if (!previous) return current.slice(0, 1);
  const existing = new Set(previous.flatMap((edition) => edition.changes.map((change) => change.text)));
  return current
    .map((edition) => ({
      ...edition,
      changes: edition.changes.filter((change) => !existing.has(change.text)),
    }))
    .filter((edition) => edition.changes.length);
}

function previousRelease(cwd, tag, releases) {
  const published = releases.filter(
    (release) => !release.draft && release.published_at && versionTag.test(release.tag_name)
  );
  const current = published.find((release) => release.tag_name === tag);
  const candidates = published
    .filter((release) => release.tag_name !== tag && (!current || release.published_at < current.published_at))
    .sort((a, b) => b.published_at.localeCompare(a.published_at));
  for (const release of candidates) {
    const ref = `refs/tags/${release.tag_name}`;
    git(cwd, "rev-parse", "--verify", `${ref}^{commit}`);
    const result = spawnSync("git", ["merge-base", "--is-ancestor", ref, `refs/tags/${tag}`], { cwd });
    if (result.status === 0) return release.tag_name;
    if (result.status !== 1) throw new Error(`Cannot compare ${release.tag_name} with ${tag}`);
  }
  return null;
}

export async function generateChangelog({ cwd = process.cwd(), tag, repository, releases }) {
  if (!versionTag.test(tag)) throw new Error("A release version tag is required");
  if (!/^[\w.-]+\/[\w.-]+$/.test(repository)) throw new Error("A repository in owner/name format is required");
  const current = readChangelogAtRef(cwd, `refs/tags/${tag}`);
  if (!current) throw new Error(`Missing ${CHANGELOG_PATH} at ${tag}`);
  const previousTag = previousRelease(cwd, tag, releases);
  const previous = previousTag ? readChangelogAtRef(cwd, `refs/tags/${previousTag}`) : null;
  const editions = selectChanges(current, previous);
  const lines = ["## 本次变更", "", "内容摘自项目更新日志；以下日期为整理日期，不代表发布日期。", ""];
  for (const edition of editions) {
    lines.push(`### ${edition.date} ${edition.title}`, "");
    for (const change of edition.changes) lines.push(`- ${change.kind}：${change.text}`);
    lines.push("");
  }
  if (!editions.length) lines.push("本次没有新增更新日志条目。", "");
  if (previousTag) {
    lines.push(`完整版本比较：[${previousTag}...${tag}](https://github.com/${repository}/compare/${previousTag}...${tag})`, "");
  }
  return lines.join("\n");
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try {
    const { values } = parseArgs({
      options: {
        tag: { type: "string" },
        repository: { type: "string" },
        releases: { type: "string" },
      },
    });
    const releases = readFileSync(values.releases, "utf8")
      .split(/\r?\n/)
      .filter(Boolean)
      .map((line) => JSON.parse(line));
    process.stdout.write(await generateChangelog({ ...values, releases }));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
