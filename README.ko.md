[English](README.md) | 한국어

# ssak-ssak

Claude Code, Codex, Antigravity용 개인 스킬 하네스: 이슈 작업, 초안 PR 생성, PR 리뷰, 오픈소스 기여, 정리.

[![version](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FSean-mn%2Fssak-ssak%2Fmain%2F.claude-plugin%2Fplugin.json&query=%24.version&label=version&color=blue)](.claude-plugin/plugin.json)
[![Claude Code](https://img.shields.io/badge/Claude_Code-plugin-D97757)](#claude-code)
[![Codex](https://img.shields.io/badge/Codex-plugin-412991)](#codex)
[![Antigravity](https://img.shields.io/badge/Antigravity-plugin-4285F4)](#antigravity)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

## 빠른 시작

`git`, `bash`(Windows는 Git Bash), `gh auth login`으로 로그인한 [GitHub CLI](https://cli.github.com/)가 필요해요.

### Claude Code

```
/plugin marketplace add Sean-mn/ssak-ssak
/plugin install ssak-ssak@ssak-ssak
```

업데이트: `/plugin marketplace update ssak-ssak` 실행 후 `/plugin`에서 플러그인을 업데이트하고 재시작해요.

### Codex

```bash
codex plugin marketplace add Sean-mn/ssak-ssak
codex plugin add ssak-ssak@ssak-ssak
```

업데이트: `codex plugin marketplace upgrade`

### Antigravity

```bash
git clone https://github.com/Sean-mn/ssak-ssak.git
agy plugin install ./ssak-ssak
```

업데이트: `git pull` 후 `agy plugin install ./ssak-ssak`을 다시 실행하세요.

## 스킬

| 명령 | 하는 일 |
|---|---|
| `/ssak-clarify <issue# \| idea> [--issue]` | 구현 전에 모호한 아이디어나 GitHub 이슈를 검증 가능한 명세로 정리해요. 저장소를 읽고 필요한 질문을 한 뒤, `--issue`를 붙이면 채팅에 GitHub 이슈 초안을 보여줘요. |
| `/ssak-issue <issue#> [issue#...]` | GitHub 이슈를 작업하고 검증 에이전트가 확인해요. 2개 이상이면 이슈별 worktree에서 병렬로 작업해요. 먼저 정찰 에이전트가 이슈마다 건드릴 파일을 찾아서, 겹치는 이슈는 한 워커에게 맡겨요. 서로 의존하는 이슈(GitHub "blocked by" 링크나 "depends on #N")는 쌓인 브랜치에서 순서대로 작업하고, 이번 실행에 없는 열린 의존 이슈가 있으면 먼저 물어봐요. 작업 전에 이슈마다 요약과 작업 방식을 보여주고, 승인하면 시작해요. |
| `/ssak-issue <issue#>... --pr` | 같은 작업 후 검증을 통과한 이슈마다 PR 초안을 보여주고, 승인하면 draft PR로 열어요. |
| `/ssak-pr [--base <branch>] [--stack <branch>...]` | 현재 브랜치의 PR 초안을 보여줘요. 스택을 지정하면 하위 브랜치부터 하나씩 초안을 보여줘요. 재사용한 검증 결과를 알려주고, 승인하면 draft PR로 열어요. |
| `/ssak-issue --find` | 아무도 맡지 않은 열린 이슈를 보여줘요. |
| `/ssak-issue <issue#> <issue#>... --herdr [model] [effort]` | 같은 작업을 하되, 워커마다 Herdr에 Claude Code 창을 따로 띄워서 직접 보고 끼어들 수 있어요. effort를 빼면 메인 에이전트가 이슈 난이도를 보고 이슈마다 골라요. |
| `/ssak-issue <issue#> <issue#>... --headless [model] [effort]` | 같은 작업을 하되, 워커마다 창 없이 백그라운드 `claude -p` 세션으로 돌려요. 워커는 명령을 내린 세션의 권한 모드와 허용 규칙을 그대로 따르고, 허용되지 않은 명령을 만나면 그 이슈는 BLOCKED로 끝나요. Claude Code CLI가 필요해요. |
| `/ssak-orchestrate [model] [effort] <task> [--no-wait]` | Herdr에 새 Claude Code 창을 띄우고 작업을 맡겨요. 모델이나 effort를 빼면 메인 창의 값을 써요. 백그라운드로 기다렸다가 끝나면 결과를 알려주고, `--no-wait`이면 띄우기만 해요. `list`, `read <name>`, `send <name> <text>`로 진행 상황을 봐요. Herdr가 필요해요. |
| `/ssak-review [low\|medium\|high\|xhigh] <pr#> [pr#...] [--comment] [--summary] [--full] [--security]` | 운영 영향, lint, 팀 규칙, 그리고 PR에 필요 없는 코드(이미 있는 헬퍼의 중복, 불필요한 의존성, 저장소가 선언한 지원 범위보다 낮은 버전용 polyfill) 중심으로 PR을 리뷰해요. effort를 생략하면 high로 리뷰해요. 변경된 부분이 연결된 이슈의 요구사항에 맞는지 보고, 테스트가 없는 동작 변경을 짚어요. 2개 이상이면 PR마다 리뷰 에이전트가 병렬로 리뷰해요. `--comment`면 지적마다 인라인 코멘트를 따로 달아요. 재리뷰할 때는 현재 HEAD에서 이전 지적을 확인하고, 지난 리뷰 이후 바뀐 부분과 직접 영향을 받는 호출부나 사용처를 살펴봐요. 새 지적만 코멘트로 달아요. `--full`을 쓰거나 지난 리뷰의 커밋과 비교할 수 없으면 PR 전체 변경을 다시 봐요. `--security`를 쓰면 effort에 관계없이 읽기 전용 `ssak-security-reviewer`가 보안 리뷰를 해요. `xhigh`에서는 인증, 시크릿, CI 같은 고위험 영역을 건드린 PR에 이 에이전트가 자동으로 실행돼요. 다른 사람 포크에서 온 PR은 그 PR의 코드를 실행(설치, lint, 빌드, 테스트)하기 전에 먼저 묻고, 허락이 없으면 읽기만으로 리뷰해요. |
| `/ssak-impact [<path-or-symbol> \| --diff [base-branch]] [--run-checks]` | 리팩터링이나 브랜치 변경이 변경 범위 밖의 어디에 영향을 줄지 찾아요. 의존 대상을 Certain, Likely, Unlikely로 나누고 근거 파일과 줄 번호를 보여줘요. 대상을 생략하면 로컬 기준 브랜치와 HEAD를 비교해요. `--run-checks`를 주면 Certain과 Likely 대상에 한해 읽기 전용 검사를 실행해요. 이벤트 변경 시 설정된 로컬 프로젝트 위키에서 외부 소비자도 찾아요. |
| `/ssak-wiki <lookup\|session\|put\|aliases\|remove> [arguments]` | 프로젝트명·이벤트명·별칭으로 필요한 사실과 근거 경로만 조회해요. 저장소 간 이벤트 의존 관계, 설계 이유, 변경 주의점을 로컬 SQLite 파일 하나에 저장해요. 위키에는 Python 3.8 이상이 필요해요. 조회 세션을 열면 같은 작업의 후속 조회가 Python 프로세스를 재사용해요. [사용 예시](skills/ssak-wiki/references/usage.md) |
| `/ssak-ci-doctor [owner/repo] [pr#]` | CI 실패의 첫 원인과 PR 변경 때문에 발생했는지 확인하고, 고칠 방법을 알려줘요. 원인이 같은 매트릭스 작업은 묶어서 중복 로그를 건너뛰어요. 번호를 빼면 방금 작업한 PR이나 현재 브랜치의 PR을 봐요. PR 변경으로 인한 실패는 승인하면 PR 브랜치에 로컬 커밋으로 고쳐요. push는 하지 않아요. |
| `/ssak-babysit [owner/repo] [pr#]` | CI 체크, 미해결 리뷰 스레드, 베이스 브랜치 충돌을 한눈에 보여주고 PR 상태를 판단해요. 번호를 빼면 방금 작업한 PR이나 현재 브랜치의 PR을 봐요. 다음 조치를 제안하고 선택을 기다려요. |
| `/ssak-deslop [base-branch] [--report-only]` | 기준 브랜치와 비교해 현재 브랜치가 커밋한 변경에서 불필요한 코드를 찾고, 정리 항목마다 근거를 보여줘요. 승인하면 기존 동작을 유지하면서 정리하고, 변경 범위에 맞는 검사를 실행한 뒤 로컬 커밋을 만들어요. `--report-only`는 정리 계획만 보여줘요. |
| `/ssak-digest [today\|week\|<period>]` | 최근 커밋, 병합되었거나 열린 PR, 로컬 워크트리를 스탠드업용으로 정리해요. 기본 기간은 최근 일주일이며 읽기 전용이에요. |
| `/ssak-respond [pr#]` | 내 PR에 달린 리뷰 코멘트에 대응해요. 해결되지 않은 스레드를 수정, 답변, 거절로 나누고, 계획을 승인하면 로컬 커밋으로 고친 뒤, 답글 초안을 승인하면 스레드마다 답글을 달아요. 번호를 빼면 현재 브랜치의 PR을 써요. push와 스레드 resolve는 하지 않아요. |
| `/ssak-conflict [base-branch] [--rebase]` | 로컬 ref를 기준으로 현재 브랜치의 머지 충돌을 미리 확인해요. 충돌이 있으면 양쪽 변경의 의도를 살리는 계획을 보여주고 승인을 받아요. 머지나 리베이스 전에 로컬 백업 ref를 만들고, 관련 검사를 실행한 뒤 로컬에서 작업을 마쳐요. Git 2.38 이상이 필요해요. |
| `/ssak-contrib <owner/repo> <issue#>` | 레포의 기여 규칙과 AI 정책을 지켜 오픈소스에 기여하고, 승인을 받은 뒤 draft PR을 열어요. |
| `/ssak-contrib <owner/repo> [--find]` | 아무도 맡지 않은 입문자용 이슈를 보여줘요. 이슈 없이 레포만 줘도 같아요. |
| `/ssak-release [patch\|minor\|major\|<version>] [--pr]` | 저장소의 규칙에 맞춰 릴리스를 준비해요. 버전, 그룹별 릴리스 노트, 수정할 파일을 제안하고 승인 후 로컬 커밋을 만들어요. `--pr`을 지정하면 브랜치를 푸시하고 초안 PR을 열기 전에 별도로 승인을 받아요. |
| `/ssak-retro [--scope repo\|skills\|session]` | 기본으로 현재 세션의 재작업, 실패, 작업 중단을 근거로 회고해요. 체크, 레포 규칙, 스킬의 구체적인 개선안을 제안하고 승인한 수정만 적용해요. |
| `/ssak-clean-up [id...]` | 스킬들이 남긴 worktree, 브랜치, 남은 handoff 파일을 정리해요. 지우기 전에 물어봐요. |

Claude Code에서는 명령이 `/ssak-ssak:ssak-issue`처럼 보일 수 있어요. Codex와 Antigravity에서는 이름으로 요청하면 돼요. 예: "ssak-issue --find 써줘".
