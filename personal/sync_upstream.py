"""同步纯上游 main，并为个人分支创建稳定版合并 PR；不自动合并或发布。"""
import json
import os
import re
import subprocess
import urllib.error
import urllib.parse
import urllib.request

UPSTREAM = "breeze-project-org/Breeze"
BASE = "personal/soutu"


def github(path, method="GET", body=None):
    headers = {
        "Authorization": "Bearer " + os.environ["GITHUB_TOKEN"],
        "Accept": "application/vnd.github+json",
        "User-Agent": "Breeze-personal-sync",
        "Content-Type": "application/json",
        "X-GitHub-Api-Version": "2022-11-28",
    }
    request = urllib.request.Request(
        "https://api.github.com" + path, method=method, headers=headers,
        data=None if body is None else json.dumps(body).encode(),
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        payload = response.read()
        return json.loads(payload) if payload else None


def git(*args, check=True):
    return subprocess.run(["git", *args], text=True, capture_output=True, check=check)


def sync():
    repo = os.environ["GITHUB_REPOSITORY"]
    if repo == UPSTREAM:
        raise RuntimeError("此脚本仅供个人 Fork 使用")
    release = github(f"/repos/{UPSTREAM}/releases/latest")
    tag = release["tag_name"]
    if not re.fullmatch(r"v\d+\.\d+\.\d+", tag):
        raise RuntimeError("上游最新 Release 不是三段稳定版本号，请人工检查")
    git("config", "user.name", "github-actions[bot]")
    git("config", "user.email", "41898282+github-actions[bot]@users.noreply.github.com")
    git("remote", "add", "upstream", f"https://github.com/{UPSTREAM}.git", check=False)
    git("fetch", "upstream", "main", f"refs/tags/{tag}:refs/tags/{tag}")
    # 不使用 force：若 main 被人工修改，失败交由维护者处理。
    git("push", "origin", "refs/remotes/upstream/main:refs/heads/main")
    git("fetch", "origin", BASE)
    base_ref = "origin/" + BASE
    if git("merge-base", "--is-ancestor", tag, base_ref, check=False).returncode == 0:
        print(f"个人分支已包含上游 {tag}")
        return
    branch = "personal/sync-" + tag
    query = urllib.parse.urlencode({"state": "open", "head": repo.split("/")[0] + ":" + branch, "base": BASE})
    if github(f"/repos/{repo}/pulls?{query}"):
        print(f"{tag} 已有待审查 PR")
        return
    git("switch", "-C", branch, base_ref)
    merged = git("merge", "--no-ff", "--no-edit", tag, check=False)
    clean = merged.returncode == 0
    if not clean:
        conflicts = git("diff", "--name-only", "--diff-filter=U").stdout.strip()
        git("merge", "--abort")
        # 以原始上游提交发起 PR，GitHub 会显示真实冲突，保留个人分支。
        git("switch", "-C", branch, tag)
    git("push", "origin", "HEAD:refs/heads/" + branch)
    body = f"上游稳定版：{release['html_url']}\n\n合并到 `{BASE}` 前请检查搜图、分享接收及图源详情跳转。此 PR 不会自动合并或发布。"
    if not clean:
        body += "\n\n存在合并冲突，需人工解决：\n```\n" + conflicts + "\n```"
    pull = github(f"/repos/{repo}/pulls", "POST", {
        "title": f"同步上游稳定版 {tag}", "head": branch, "base": BASE, "body": body,
    })
    print("已创建 PR：" + pull["html_url"])
    # GITHUB_TOKEN 创建的 PR 不触发 pull_request 事件，显式派发个人 CI。
    if clean:
        github(f"/repos/{repo}/actions/workflows/personal-android.yml/dispatches", "POST", {
            "ref": branch, "inputs": {"publish": "false"},
        })


if __name__ == "__main__":
    sync()
