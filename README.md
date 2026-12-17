# howls-skills

Marketplace `howls-skills` — bộ skill cá nhân của Howl. Repo này chứa `.claude-plugin/marketplace.json` và `install.sh` (cài skill cho claude, codex, agy); mỗi plugin nằm ở repo riêng, có version, changelog và tag `vX.Y.Z` riêng.

Nguồn: GitHub `github.com/howls-skills/<repo>` (public). Remote dự phòng và repo cá nhân không nằm trong repo này: khai báo trong file cấu hình riêng (mục "Cấu hình cá nhân" bên dưới).

| Plugin | Repo | Việc |
|---|---|---|
| `howls-orca` | [howls-skills/howls-orca](https://github.com/howls-skills/howls-orca) | Kênh thực thi chính của PM (`pm-orca`): chạy team qua terminal Orca (stablyai/orca) — một run = một tab, pane gốc là PM (Claude), **BA chạy trên pane `agy` model Neon (`auto-neon`)**, Dev / Tester / DevOps chạy Frontier DAG trên pane agy / codex hoặc muse headless, `scripts/merge.sh` kiểm targeted test và merge (không tốn lượt LLM); worktree ở `.howl/.wt/`; xoay account bằng `howl`. Nằm trong `howls-team`. |
| `howls-herdr` | [howls-skills/howls-herdr](https://github.com/howls-skills/howls-herdr) | **Deprecated — dùng `howls-orca`.** PM (`pm-herdr`) chạy team qua pane Herdr; chỉ còn sửa lỗi, giữ để tương thích. |
| `howls-tester` | [howls-skills/howls-tester](https://github.com/howls-skills/howls-tester) | Vai Tester: `tester-testcase` (test case blackbox từ SRS, mức happy/normal/carefully), `tester-run` (chạy web/API, ghi kết quả ngay, batch bug, retest), `tester-evidence`, `tester-report`; test web bằng trình duyệt của Orca, Playwright MCP chỉ khi brief / cấu hình ghi rõ; tự đăng nhập bằng tài khoản test trong `.howl/tester/.env`; đầu ra `.howl/tester/`. |
| `howls-teacher` | [howls-skills/howls-teacher](https://github.com/howls-skills/howls-teacher) | 9 skill soạn giáo án, phiếu bài tập, đề kiểm tra, chấm bài Toán tiếng Việt; bộ 7 file mỗi buổi dạy Tin học; `.docx` có chữ ký giáo viên. |
| `howls-pm` | [howls-skills/howls-pm](https://github.com/howls-skills/howls-pm) | Vai PM: `pm-orchestrate` (kế hoạch, gate, giao việc, điều phối batch), `pm-init` (block `howl:context` trong AGENTS.md, khung `.howl/`), `pm-case-study` (case study, retro), `pm-evolve` (mọi vai tự nâng cấp skill dự án), `pm-bug-sync` (xuất bug ra xlsx, đồng bộ trạng thái bug nguồn Jira); đầu ra `.howl/pm/`. |
| `howls-ba` | [howls-skills/howls-ba](https://github.com/howls-skills/howls-ba) | Vai BA: `ba-srs` (đọc hiểu/viết SRS), `ba-design` (thiết kế, kiến trúc, ADR), `ba-ui` (`.howl/ba/DESIGN.md`, nguồn sự thật UI); đầu ra `.howl/ba/`. |
| `howls-dev` | [howls-skills/howls-dev](https://github.com/howls-skills/howls-dev) | Vai Dev: `dev-codemap`, `dev-implement` (plan task, code, unit test C1 ≥ 90%), `dev-review`, `dev-bugfix` (fix theo batch), `dev-docs` (README, changelog, wiki dự án nhiều trang HTML có tìm kiếm và xuất PDF/DOCX); đầu ra `.howl/dev/`, `.howl/wiki/`, mở từ `.howl/index.html`. |
| `howls-devops` | [howls-skills/howls-devops](https://github.com/howls-skills/howls-devops) | Vai DevOps: `devops-pipeline` (CI/CD), `devops-deploy`, `devops-release`, `devops-monitor`; đầu ra `.howl/devops/`. |
| `howls-lib` | [howls-skills/howls-lib](https://github.com/howls-skills/howls-lib) | Thư viện script dùng chung của bộ howls (`resolve-cmds`, `c1-gate`, `changelog`, `wiki`, `batch_table`, `xlsx_xml`, `mask-secrets`…); skill gọi `../howls-lib/scripts/<tên>`. `install.sh` tự cài kèm khi chọn pm/dev/tester/devops. Chế độ Claude plugin chưa hỗ trợ (đường dẫn anh em không có trong plugin cache) — dùng `install.sh`. |
| `howls-team` | [plugins/howls-team](plugins/howls-team) | Bộ gộp (chỉ cho Claude plugin), không có skill riêng, có lệnh `/pm <yêu cầu>` (= `pm-orchestrate`): cài một lệnh được cả howls-pm, howls-ba, howls-dev, howls-tester, howls-devops, howls-orca, howls-herdr (deprecated) qua `dependencies`. |

## Cài đặt (chính): `install.sh`

Một bản thật + symlink tương đối cho mọi provider (claude đọc `~/.claude/skills`, codex và agy đọc `~/.agents/skills`). Repo public nên không cần đăng nhập GitHub; SSH key chỉ giúp tải nhanh hơn.

```bash
gh api -H 'Accept: application/vnd.github.raw' repos/howls-skills/howls-skills-marketplace/contents/install.sh | bash
# hoặc từ bản clone:  bash install.sh            (không flag → hỏi main / workers / scope)
```

| Flag | Ý nghĩa |
|---|---|
| `--main claude\|codex\|agy` | provider giữ bản thật (mặc định agy, không có thì codex, rồi claude) |
| `--workers a,b\|none` | provider còn lại được link (mặc định: mọi provider đã cài) |
| `--scope user\|project`, `--project DIR` | cài cho user (`~/`) hoặc cho dự án (`<project>/.claude/skills`, `<project>/.agents/skills`) |
| `--repos pm,ba,dev,tester,devops,orca` | bộ mặc định; thêm `herdr` (deprecated), `teacher` (còn phải chạy installer riêng cho deps Python) |
| `--ref latest\|main\|TAG`, `--from DIR` | tag mới nhất (mặc định) / nhánh / tag cụ thể; `--from` lấy working tree `howls-*` trong DIR, không cần mạng |
| `--copy` | bản thật ở cả hai thư mục, không symlink |
| `--adopt` | tiếp quản thư mục cùng tên do `npx skills` cài (chuyển vào backup, xoá khỏi `.skill-lock.json`) |
| `--replace-plugins` | gỡ Claude plugin howls trùng trước khi cài (mặc định chỉ in lệnh gỡ và bỏ qua thư mục Claude) |
| `--playwright` | cài `~/.howl/bin/playwright-mcp.sh` và đăng ký MCP `playwright` cho codex / agy |
| `--dry-run`, `--status`, `--uninstall`, `--self-check`, `-y` | xem trước, kiểm tra trạng thái, gỡ đúng những gì script đã cài, tự kiểm tra trong HOME tạm, không hỏi |

### Cấu hình cá nhân

Thông tin riêng của từng người (máy chủ git dự phòng, repo cá nhân) đặt trong `${XDG_CONFIG_HOME:-~/.config}/howls/install.conf`, không commit vào repo nào. Mỗi dòng một khoá `KEY=VALUE`; script chỉ đọc như dữ liệu, không chạy nội dung file.

```ini
backup_remote=https://git.example.com/howls-skills   # thử sau GitHub: <base>/howls-<repo>.git
extra_repos=claude-init                              # thêm howls-claude-init vào bộ mặc định khi không truyền --repos
```

Script chỉ sửa / xoá những gì nó ghi trong manifest (`~/.howl/install/manifest.tsv` hoặc `<project>/.howl/install/manifest.tsv`); chạy lại không đổi gì nếu nguồn không đổi.

## Cài đặt (thay thế): Claude Code plugin

Chỉ dùng claude, không cần codex / agy:

```bash
claude plugin marketplace add git@github.com:howls-skills/howls-skills-marketplace.git
claude plugin install howls-team@howls-skills   # = howls-pm + howls-ba + howls-dev + howls-tester + howls-devops + howls-orca + howls-herdr
claude plugin install howls-teacher@howls-skills
# hoặc cài lẻ: howls-pm, howls-ba, howls-dev, howls-tester, howls-devops, howls-orca @howls-skills
```

Không cài cả plugin lẫn `install.sh` cho Claude: skill sẽ bị nạp hai lần (`install.sh --status` báo trùng).

## Yêu cầu

- howls-orca: app Orca đang chạy và CLI `orca`.
- howls-tester: Python 3 có openpyxl (+ Pillow); test web dùng trình duyệt của Orca, dự phòng Playwright MCP (`install.sh --playwright`, cần Node/npx).
- howls-teacher: deps Python và chữ ký giáo viên (`install.sh` của repo đó); howls-herdr (deprecated): Herdr + agy. Chi tiết xem README từng repo.

## Release plugin

Plugin release (bump version + tag `vX.Y.Z` ở repo plugin) ⇒ sync `version` của entry tương ứng trong `.claude-plugin/marketplace.json` ở đây; push `gh` (GitHub) trước, rồi remote dự phòng `origin` nếu có.
