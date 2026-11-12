# howls-skills

Marketplace Claude Code `howls-skills` — bộ skill cá nhân của Howl. Repo này chỉ chứa `.claude-plugin/marketplace.json`; mỗi plugin nằm ở repo riêng, có version, changelog và tag `vX.Y.Z` riêng.

| Plugin | Repo | Việc |
|---|---|---|
| `howls-claude-init` | [howls-skills/howls-claude-init](https://scm.howlpendragon.io.vn/howls-skills/howls-claude-init) | Bootstrap Claude Code trên máy mới: settings.json, CLAUDE.md, marketplace, plugin, skill, MCP server, alias shell. |
| `howls-herdr` | [howls-skills/howls-herdr](https://scm.howlpendragon.io.vn/howls-skills/howls-herdr) | PM (`pm-herdr`) chạy team song song qua Herdr: pane dev (worktree), reviewer, tester, devops; chuyển batch bug/fix theo sự kiện; xong tự merge về `feat/<slug>` và dọn worktree; model Gemini mới nhất, đổi account khi hết quota. |
| `howls-orca` | [howls-skills/howls-orca](https://scm.howlpendragon.io.vn/howls-skills/howls-orca) | PM (`pm-orca`) chạy team qua terminal Orca (stablyai/orca), song song với `pm-herdr`; thử nghiệm, chọn ở câu hỏi executor của `pm-orchestrate`, không nằm trong `howls-team` |
| `howls-tester` | [howls-skills/howls-tester](https://scm.howlpendragon.io.vn/howls-skills/howls-tester) | Vai Tester: `tester-testcase` (test case blackbox từ SRS, mức happy/normal/carefully), `tester-run` (chạy web/API, ghi kết quả ngay, batch bug, retest), `tester-evidence`, `tester-report`; test web trên profile trống, tự đăng nhập bằng tài khoản test trong `.howl/tester/.env`; đầu ra `.howl/tester/`. |
| `howls-teacher` | [howls-skills/howls-teacher](https://scm.howlpendragon.io.vn/howls-skills/howls-teacher) | 9 skill soạn giáo án, phiếu bài tập, đề kiểm tra, chấm bài Toán tiếng Việt; bộ 7 file mỗi buổi dạy Tin học; `.docx` có chữ ký giáo viên. |
| `howls-pm` | [howls-skills/howls-pm](https://scm.howlpendragon.io.vn/howls-skills/howls-pm) | Vai PM: `pm-orchestrate` (kế hoạch, gate, giao việc, điều phối batch), `pm-case-study` (case study, retro), `pm-evolve` (mọi vai tự nâng cấp skill dự án), `pm-bug-sync` (xuất bug ra xlsx, đồng bộ trạng thái bug nguồn Jira); đầu ra `.howl/pm/`. |
| `howls-ba` | [howls-skills/howls-ba](https://scm.howlpendragon.io.vn/howls-skills/howls-ba) | Vai BA: `ba-srs` (đọc hiểu/viết SRS), `ba-design` (thiết kế, kiến trúc, ADR); đầu ra `.howl/ba/`. |
| `howls-dev` | [howls-skills/howls-dev](https://scm.howlpendragon.io.vn/howls-skills/howls-dev) | Vai Dev: `dev-codemap`, `dev-implement` (plan task, code, unit test C1 ≥ 90%), `dev-review`, `dev-bugfix` (fix theo batch), `dev-docs`; đầu ra `.howl/dev/`. |
| `howls-devops` | [howls-skills/howls-devops](https://scm.howlpendragon.io.vn/howls-skills/howls-devops) | Vai DevOps: `devops-pipeline` (CI/CD), `devops-deploy`, `devops-release`, `devops-monitor`; đầu ra `.howl/devops/`. |
| `howls-team` | [plugins/howls-team](plugins/howls-team) | Bộ gộp 5 vai, không có skill riêng, có lệnh `/pm <yêu cầu>` (= `pm-orchestrate`): cài một lệnh được cả howls-pm, howls-ba, howls-dev, howls-tester, howls-devops, howls-herdr (qua `dependencies`). Vẫn cài lẻ từng plugin được. |

## Cài đặt

```bash
# Claude Code plugin
claude plugin marketplace add https://scm.howlpendragon.io.vn/howls-skills/howls-skills.git
claude plugin install howls-claude-init@howls-skills
claude plugin install howls-herdr@howls-skills
claude plugin install howls-teacher@howls-skills
claude plugin install howls-tester@howls-skills
claude plugin install howls-team@howls-skills   # = howls-pm + howls-ba + howls-dev + howls-tester + howls-devops + howls-herdr
claude plugin install howls-pm@howls-skills
claude plugin install howls-ba@howls-skills
claude plugin install howls-dev@howls-skills
claude plugin install howls-devops@howls-skills

# npx skills (mọi agent hỗ trợ Agent Skills) — trỏ thẳng repo plugin
npx skills add https://scm.howlpendragon.io.vn/howls-skills/howls-claude-init.git -g -a claude-code
npx skills add https://scm.howlpendragon.io.vn/howls-skills/howls-herdr.git -g -a claude-code
npx skills add https://scm.howlpendragon.io.vn/howls-skills/howls-teacher.git -a claude-code
npx skills add https://scm.howlpendragon.io.vn/howls-skills/howls-tester.git -a claude-code
npx skills add https://scm.howlpendragon.io.vn/howls-skills/howls-pm.git -a claude-code
npx skills add https://scm.howlpendragon.io.vn/howls-skills/howls-ba.git -a claude-code
npx skills add https://scm.howlpendragon.io.vn/howls-skills/howls-dev.git -a claude-code
npx skills add https://scm.howlpendragon.io.vn/howls-skills/howls-devops.git -a claude-code
```

Bộ teacher còn cần deps Python và chữ ký giáo viên (`install.sh`); howls-claude-init cần chạy `setup.mjs`; howls-herdr cần Herdr + agy; howls-tester cần Python 3 có openpyxl (+ Pillow) và Playwright MCP cho test web. Chi tiết xem README từng repo.

## Release plugin

Plugin release (bump version + tag `vX.Y.Z` ở repo plugin) ⇒ sync `version` của entry tương ứng trong `.claude-plugin/marketplace.json` ở đây.
