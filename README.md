# howls-skills

Marketplace Claude Code `howls-skills` — bộ skill cá nhân của Howl. Repo này chỉ chứa `.claude-plugin/marketplace.json`; mỗi plugin nằm ở repo riêng, có version, changelog và tag `vX.Y.Z` riêng.

| Plugin | Repo | Việc |
|---|---|---|
| `howls-claude-init` | [howls-skills/howls-claude-init](https://scm.howlpendragon.io.vn/howls-skills/howls-claude-init) | Bootstrap Claude Code trên máy mới: settings.json, CLAUDE.md, marketplace, plugin, skill, MCP server, alias shell. |
| `howls-herdr` | [howls-skills/howls-herdr](https://scm.howlpendragon.io.vn/howls-skills/howls-herdr) | Claude làm PM kiêm BA điều phối team agy qua Herdr: spec + plan → build → test, 2 gate duyệt, battle review tuỳ chọn. |
| `howls-tester` | [howls-skills/howls-tester](https://scm.howlpendragon.io.vn/howls-skills/howls-tester) | 4 skill kiểm thử web/API dùng chung nhiều dự án: checklist/test case từ SRS, chạy test, bằng chứng lỗi, báo cáo. |
| `howls-teacher` | [howls-skills/howls-teacher](https://scm.howlpendragon.io.vn/howls-skills/howls-teacher) | 9 skill soạn giáo án, phiếu bài tập, đề kiểm tra, chấm bài Toán tiếng Việt; bộ 7 file mỗi buổi dạy Tin học; `.docx` có chữ ký giáo viên. |

## Cài đặt

```bash
# Claude Code plugin
claude plugin marketplace add https://scm.howlpendragon.io.vn/howls-skills/howls-skills.git
claude plugin install howls-claude-init@howls-skills
claude plugin install howls-herdr@howls-skills
claude plugin install howls-teacher@howls-skills
claude plugin install howls-tester@howls-skills

# npx skills (mọi agent hỗ trợ Agent Skills) — trỏ thẳng repo plugin
npx skills add https://scm.howlpendragon.io.vn/howls-skills/howls-claude-init.git -g -a claude-code
npx skills add https://scm.howlpendragon.io.vn/howls-skills/howls-herdr.git -g -a claude-code
npx skills add https://scm.howlpendragon.io.vn/howls-skills/howls-teacher.git -a claude-code
npx skills add https://scm.howlpendragon.io.vn/howls-skills/howls-tester.git -a claude-code
```

Bộ teacher còn cần deps Python và chữ ký giáo viên (`install.sh`); howls-claude-init cần chạy `setup.mjs`; howls-herdr cần Herdr + agy; howls-tester cần Python 3 có openpyxl (+ Pillow) và Playwright MCP cho test web. Chi tiết xem README từng repo.

## Release plugin

Plugin release (bump version + tag `vX.Y.Z` ở repo plugin) ⇒ sync `version` của entry tương ứng trong `.claude-plugin/marketplace.json` ở đây.
