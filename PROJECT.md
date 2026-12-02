# PROJECT.md — Hệ thống Quản lý công tác PCCC & CNCH

Tài liệu sống mô tả dự án và **nhật ký các feature đã làm**. Mỗi feature mới phải ghi thêm một mục
vào [§6 Nhật ký feature](#6-nhật-ký-feature) (xem quy tắc ở [§7](#7-quy-tắc-khi-làm-feature)).

Chi tiết chạy dự án: [README.md](README.md). API và cơ chế bảo mật backend: [pccc-BE/README.md](pccc-BE/README.md).
Quy tắc nghiệp vụ/kỹ thuật: [AGENT.md](AGENT.md), [RULES.md](RULES.md), [CHECKLIST.md](CHECKLIST.md).

---

## 1. Tổng quan

Hệ thống quản lý công tác phòng cháy, chữa cháy và cứu nạn, cứu hộ cho **PC07 — Đội Khu vực 10**,
xây dựng theo `URD_He_thong_Quan_ly_PCCC_CNCH_PC07_v1.0.docx`. Môi trường demo chỉ dùng dữ liệu mẫu
(NFR-02, BR-12).

Hệ thống gồm 11 phân hệ:

| Mã  | Phân hệ                      | Mã  | Phân hệ                         |
| --- | ---------------------------- | --- | ------------------------------- |
| M01 | Quản trị & phân quyền        | M07 | Lịch, công việc, KPI            |
| M02 | Tổ chức, cán bộ, địa bàn     | M08 | Báo cáo, deadline               |
| M03 | Cơ sở & hồ sơ                | M09 | Sự cố                           |
| M04 | Vi phạm, đình chỉ, khắc phục | M10 | Tra cứu, dashboard, cảnh báo    |
| M05 | Văn bản pháp luật/quy chuẩn  | M11 | Số hóa, import/export, vận hành |
| M06 | Công tác kiểm tra            |     |                                 |

Vai trò: A01 Chỉ huy, A02 Tổ trưởng, A03 Cán bộ kiểm tra, A04 Cán bộ tổng hợp, A05 Quản trị,
A06 Người xem, A07 (chưa kích hoạt). Quyền = **RBAC** (`Mxx.view/edit…`) **+ phạm vi dữ liệu**
(`all` / `unit` / `region` / `facility`, kết hợp OR, unit bao gồm đơn vị con).

## 2. Kiến trúc

**Monorepo pnpm, kiến trúc modular monolith:** một repo chứa hai ứng dụng; backend là **một
process, một database**, chia thành các module nghiệp vụ độc lập.

```
Trình duyệt ──► pccc-FE: Next.js 16 (cổng 3000) ──/api/*──► pccc-BE: Node.js (cổng 4000) ──► PostgreSQL
                src/proxy.ts kiểm tra session                app.js → modules/*/routes
```

| Phần    | Công nghệ                                                                                            |
| ------- | ---------------------------------------------------------------------------------------------------- |
| pccc-FE | Next.js 16 App Router, React 19, TypeScript, Tailwind v4, shadcn/ui, Recharts, react-hook-form + zod |
| pccc-BE | Node.js >= 22.13, ES modules; PostgreSQL qua `pg`, PGlite (PostgreSQL nhúng) cho local/test          |
| Auth    | Session cookie HttpOnly `pccc_session`, mật khẩu scrypt, kiểm tra Origin chống CSRF                  |
| Test    | `node:test` + `node:assert/strict`, DB `:memory:`, gọi HTTP thật                                     |
| Tooling | pnpm workspace; ESLint + Prettier dùng chung ở root; CI GitHub Actions                               |

**Quy tắc module backend:**

- Mỗi module ở `pccc-BE/src/modules/<module>/` gồm `<module>.service.js` (logic nghiệp vụ, SQL, kiểm
  tra quyền/scope) và `<module>.routes.js` (khai báo route, đọc input HTTP, gọi service).
- Route là object `{ method, path, public?, handle(ctx, match) }`; `handle` trả về body JSON (200),
  lỗi ném `ApiError`. Đăng ký routes của module trong mảng `routes` ở `pccc-BE/src/app.js`.
- `app.js` lo phần chung: CORS, kiểm tra Origin, xác thực session (mọi route không `public`, kể cả
  đường dẫn không tồn tại → 401 trước 404), xử lý lỗi.
- Module chỉ import `*.service.js` của module khác và `core/*`; không import `*.routes.js`.

> Next.js trong repo là bản có breaking change — đọc `pccc-FE/node_modules/next/dist/docs/` trước khi
> viết code frontend (xem [pccc-FE/AGENTS.md](pccc-FE/AGENTS.md)).

## 3. Cấu trúc thư mục

```
pccc/
├── pccc-FE/                 # Frontend Next.js (package pccc-fe)
│   ├── src/
│   │   ├── app/(app)/       # Màn hình trong layout có sidebar (mỗi thư mục = 1 route)
│   │   ├── app/dang-nhap, doi-mat-khau, khong-co-quyen
│   │   ├── components/      # ui/ (shadcn), layout/, shared/, forms/, charts/
│   │   ├── data/            # types.ts, mock.ts (dữ liệu hư cấu), schemas.ts (zod), thong-ke.ts
│   │   ├── lib/             # auth-contract.ts, insights-contract.ts, backend.ts, navigation.ts, utils.ts
│   │   └── proxy.ts         # Chặn route theo session/quyền
│   ├── next.config.ts, tsconfig.json, components.json, postcss.config.mjs
│   └── .env.example         # BACKEND_URL
├── pccc-BE/                 # Backend Node.js API (package pccc-be)
│   ├── migrations/          # 001-auth.sql … 008-inspection-planning.sql (không sửa migration đã phát hành)
│   ├── scripts/             # migrate.js, seed.js, check.js
│   ├── src/
│   │   ├── app.js           # Tạo HTTP server, middleware chung, đăng ký routes các module
│   │   ├── server.js        # Đọc env, mở DB, listen
│   │   ├── core/            # database, errors, validation, password, http (readJson, findRoute), seed
│   │   └── modules/
│   │       ├── auth/            # UC-ADM-01 login/logout/session/đổi mật khẩu, audit
│   │       ├── authorization/   # RBAC + bộ lọc scope dùng chung (chỉ service)
│   │       ├── administration/  # UC-ADM-03 cấu hình vai trò, tài khoản, scope, audit log
│   │       ├── facilities/      # M03 danh sách/chi tiết cơ sở theo scope
│   │       ├── search/          # UC-SYS-01 tìm kiếm toàn hệ thống
│   │       ├── dashboard/       # UC-SYS-02 dashboard
│   │       ├── audit/           # Service audit dùng chung + UC-SYS-05 nhật ký hệ thống
│   │       ├── legal-documents/ # M05 kho văn bản pháp luật/quy chuẩn (UC-DOC-01/02)
│   │       ├── inspections/     # M06 thực hiện kiểm tra, biên bản, kết luận, hậu kiểm (UC-INS-06..09)
│   │       └── inspection-planning/ # M06 kế hoạch, chỉ tiêu, lịch, thông báo, dời lịch (UC-INS-01..05)
│   ├── test/                # *.test.js — chạy bằng `pnpm test`
│   └── .env.example
├── tests/auth-integration.test.mjs  # Test tích hợp pccc-FE build + pccc-BE
├── scripts/format-auth.mjs  # Prettier check cho các file đã chuẩn hóa
├── .github/workflows/ci.yml
├── package.json             # Script chạy chung + tooling (eslint, prettier)
└── pnpm-workspace.yaml
```

## 4. Lệnh thường dùng (tại root)

| Mục đích                  | Lệnh                                                                |
| ------------------------- | ------------------------------------------------------------------- |
| Cài đặt                   | `pnpm install`                                                      |
| Chạy dev                  | `pnpm dev:be` + (terminal khác) `pnpm dev:fe`                       |
| Migration / seed          | `pnpm migrate` / `pnpm seed`                                        |
| Test backend              | `pnpm test`                                                         |
| Kiểm tra cú pháp backend  | `pnpm check`                                                        |
| Lint / typecheck / build  | `pnpm lint` / `pnpm typecheck` / `pnpm build`                       |
| Test tích hợp (sau build) | `pnpm test:integration`                                             |
| Format                    | `pnpm format:check`                                                 |
| Chạy riêng 1 app          | `pnpm --filter pccc-fe <script>` / `pnpm --filter pccc-be <script>` |

CI: [.github/workflows/ci.yml](.github/workflows/ci.yml) chạy toàn bộ các lệnh trên (Node 22) cho mỗi
PR và mỗi push vào `main`. PR phải xanh CI mới được merge.

## 5. Trạng thái hiện tại

- **Đã nối API thật:** đăng nhập, đổi mật khẩu, cấu hình vai trò/phạm vi (`/quan-tri/vai-tro`),
  dashboard `/`, tra cứu `/tra-cuu`, kho văn bản `/van-ban`, nhật ký `/quan-tri/nhat-ky`,
  kế hoạch/chỉ tiêu `/kiem-tra/ke-hoach`, hồ sơ định kỳ `/kiem-tra/cuoc-kiem-tra`, lịch/thông báo
  `/kiem-tra/lich`, thực hiện kiểm tra `/kiem-tra/thuc-hien`, checklist `/kiem-tra/checklist`.
- **Còn dùng dữ liệu mẫu tĩnh:** các màn hình nghiệp vụ còn lại (`pccc-FE/src/data/mock.ts`); biểu mẫu chỉ
  log console + toast, điểm nối API ở `onSubmit`.
- **Chưa chốt với người dùng:** Q01, Q02 (ma trận quyền — grants seed chỉ là mẫu), Q04–Q12, Q15.

## 6. Nhật ký feature

Thêm mục mới **ở cuối** danh sách, theo mẫu ở §7.

### F01 — Authentication & Authorization (UC-ADM-01, UC-ADM-03)

- **Người làm / branch:** KHAI — `Feature--Authentication-&-Authorization` (PR #1)
- **Mô tả:** Đăng nhập bằng tài khoản nội bộ (Q13), session cookie HttpOnly, đổi mật khẩu lần đầu có
  nút bỏ qua, RBAC theo 7 vai trò × 11 phân hệ, phạm vi dữ liệu unit/region/facility/all, audit
  append-only, rate limit đăng nhập, chống CSRF bằng Origin.
- **Backend:** `migrations/001-auth.sql`; modules `auth`, `authorization`, `administration`,
  `facilities`; `core/password.js`, `core/validation.js`; API `/api/auth/*`, `/api/authorization/*`,
  `/api/audit-logs`, `/api/facilities`.
- **Frontend:** `/dang-nhap`, `/doi-mat-khau`, `/khong-co-quyen`, `/quan-tri/vai-tro`, `src/proxy.ts`,
  `src/lib/auth-contract.ts` (trong `pccc-FE`).
- **Test:** `pccc-BE/test/auth.test.js` (18 test: migration, seed, login/session, rate limit, CSRF,
  RBAC, scope, audit), `tests/auth-integration.test.mjs`.
- **Ghi chú:** Ma trận quyền seed chưa phải quyền chính thức (Q02).

### F02 — Global Search & Basic Dashboard (UC-SYS-01, UC-SYS-02 — SCRUM-18)

- **Người làm / branch:** HUY — `feature/SCRUM-18-global-search-dashboard`
- **Mô tả:** Tìm kiếm toàn hệ thống không dấu, nhóm kết quả theo loại (cơ sở, cán bộ, khu vực, đơn
  vị); dashboard số cơ sở/khu vực/cán bộ và phân bổ theo khu vực, theo cán bộ. Mọi số liệu lọc theo
  scope trong SQL trước count/limit.
- **Backend:** `migrations/003-search-dashboard.sql` (view `facility_overview`, `officer_directory`);
  modules `search`, `dashboard`; API `/api/search`, `/api/dashboard`,
  `/api/dashboard/facilities-by-region`, `/api/dashboard/facilities-by-officer`. Quyền M10.view
  (+ M03.view cho dữ liệu cơ sở/cán bộ).
- **Frontend (`pccc-FE`):** `src/app/(app)/page.tsx`, `src/app/(app)/tra-cuu/page.tsx`,
  `src/components/charts/dashboard-charts.tsx`, `src/lib/insights-contract.ts`.
- **Test:** `pccc-BE/test/search-dashboard.test.js` (7 test: view, tổng khớp breakdown, các loại
  scope, phân trang, tìm không dấu, không lộ dữ liệu ngoài scope, quyền và giới hạn input).
- **Ghi chú:** Tên cán bộ lấy từ bảng `accounts` đến khi có bảng cán bộ chung — khi đó chỉ thay view
  `officer_directory`.

### F03 — Legal Document & Audit Log Management (UC-DOC-01, UC-DOC-02, UC-SYS-05)

- **Người làm / branch:** KHAI — `feature/Legal-Document-&-Audit-Log-Management` (PR #4)
- **Mô tả:** Kho văn bản M05: tìm kiếm/lọc, thêm/sửa/phân loại, đính kèm PDF hoặc link, lịch sử thay
  đổi; nhật ký hệ thống đọc audit thật, lọc theo người dùng/thời gian/feature/thao tác. Chi tiết quyền
  và API ở [pccc-BE/LEGAL_DOCUMENTS.md](pccc-BE/LEGAL_DOCUMENTS.md).
- **Backend:** `migrations/004-legal-documents-audit.sql`; modules `legal-documents`, `audit`
  (`writeAudit`/`audit` dùng chung cho mọi module); API `/api/legal-documents*`,
  `/api/legal-document-categories`, `/api/audit-logs` (có bộ lọc). Seed cấp M05.
- **Frontend (`pccc-FE`):** `/van-ban` (danh sách, `[id]`, `them`, `[id]/sua`), `/quan-tri/nhat-ky`,
  `legal-document-editor.tsx`, `audit-history.tsx`, `src/lib/legal-document-*.ts`, `use-api-data.ts`.
- **Test:** `pccc-BE/test/legal-documents.test.js` (7 test: nâng cấp DB cũ, seed, quyền/scope,
  validation, PDF, lịch sử, audit), mở rộng `tests/auth-integration.test.mjs`.
- **Ghi chú:** Biến PostgreSQL trong `.env.example` chỉ là chuẩn bị, backend chưa đọc. Khi merge vào
  cấu trúc mới (F04), route của `app.js` được chuyển sang `legal-documents.routes.js`/`audit.routes.js`.

### F04 — Tái cấu trúc monorepo + modular monolith, CI, pnpm

- **Người làm / branch:** HUY — `ci` (PR #3)
- **Mô tả:** CI GitHub Actions (format, lint, typecheck, test, check, build, integration); chuyển npm
  → pnpm workspace; đổi `Backend` → `pccc-BE`, frontend vào `pccc-FE`; tách `app.js` thành routes
  theo module (`modules/*/*.routes.js`) và hạ tầng chung `core/`. Không đổi API hay hành vi.
- **Backend:** `src/core/http.js` (`readJson`, `findRoute`), `src/modules/*/`, `app.js` chỉ còn
  middleware chung + bảng routes.
- **Frontend:** chỉ di chuyển vào `pccc-FE/`, không đổi code.
- **Test:** `pccc-BE/test/router.test.js` (2 test: khớp route theo method/path/RegExp; public route,
  401 trước 404, dispatch đúng module). Toàn bộ 27 test backend + test tích hợp pass.
- **Ghi chú:** `AGENTS.md` của Next.js chuyển vào `pccc-FE/` vì `next dev` sinh file này trong thư mục
  app.

### F05 — Inspection Execution & Result Management (UC-INS-06, UC-INS-07, UC-INS-08, UC-INS-09 — SCRUM-22)

- **Người làm / branch:** HUY — `feature/SCRUM-22-inspection-execution`
- **Mô tả:** Luồng Cuộc kiểm tra → Checklist → Biên bản → Kết quả → Kết luận → Hậu kiểm trên cùng
  `inspection_id`. Mở checklist và hướng dẫn theo loại cơ sở; tick từng nội dung + ghi chú; tải
  biên bản/hình ảnh/tài liệu (PDF/JPEG/PNG); kết quả + kết luận; hoàn thành chỉ khi đủ nội dung bắt
  buộc, kết luận và biên bản (BR-02); một yêu cầu hậu kiểm mở mỗi lúc; tạo kiểm tra đột xuất/chuyên
  đề. Chỉ huy (A01) và Phó chỉ huy (A02) tạo checklist mới (UC-INS-06). Checklist có **Lưu nháp** và **Chốt kết quả** (chốt xong không sửa được, trạng thái "Đã đánh giá"). State `planned → in_progress → evaluated → completed`, khóa lạc quan bằng `version`, audit mọi mutation.
- **Backend:** `migrations/005-inspections.sql`, `006-inspection-checklist-authoring.sql`, `007-inspection-results-submission.sql` (`inspections`, `inspection_checklists`,
  `inspection_checklist_items`, `inspection_results`, `inspection_documents`,
  `follow_up_inspections`); module `inspections`; seed `core/seed-inspections.js`; API
  `/api/inspections*`, `/api/inspection-checklists*`. Quyền M06.view/create/edit + scope cơ sở;
  tạo checklist cần M06.create + vai trò A01/A02 (`requireChecklistAuthor`).
  Chi tiết ở [pccc-BE/INSPECTIONS.md](pccc-BE/INSPECTIONS.md).
- **Frontend (`pccc-FE`):** `/kiem-tra/thuc-hien` (danh sách), `/kiem-tra/thuc-hien/tao` (đột
  xuất/chuyên đề), `/kiem-tra/thuc-hien/[id]` (tab Checklist, Biên bản & tài liệu, Kết luận, Hậu
  kiểm), `/kiem-tra/checklist`, `/kiem-tra/checklist/tao`; `src/lib/inspection-contract.ts`, `inspection-server.ts`; `canVisit`
  và menu M06.
- **Test:** `pccc-BE/test/inspections.test.js` (6 test: migration/seed idempotent + constraint,
  luồng đầy đủ + audit, validate input/file/state/version, 401/403, scope list/detail/file/mutation
  và scope rỗng, tạo checklist chỉ A01/A02 + validate/trùng tên/audit). Hai test cũ đổi số migration cứng thành đếm file `migrations/*.sql`.
- **Ghi chú:** Checklist seed là mẫu (Q04); loại cơ sở chưa có trong `facilities` nên lọc checklist
  qua tham số. Quyền M06 seed là mẫu (Q02) và không áp vào DB đã có tài khoản. Bảng `inspections`
  được F06 mở rộng bằng migration mới, không tạo nguồn hồ sơ song song.

### F06 — Inspection Planning & Scheduling (UC-INS-01, UC-INS-02, UC-INS-03, UC-INS-04, UC-INS-05)

- **Người làm / branch:** Codex — `feature/inspection-planning-scheduling`
- **Mô tả:** Luồng kế hoạch năm → phân bổ chỉ tiêu tháng/tuần/cán bộ/địa bàn → chọn cơ sở theo
  scope → tạo hồ sơ kiểm tra định kỳ và lịch → lập/gửi thông báo → dời lịch bắt buộc lý do. Chỉ
  tiêu là mức tối thiểu, số thực hiện được phép vượt; ngày cũ/ngày mới, lý do, actor và thời gian
  dời lịch được giữ append-only; mọi mutation quan trọng có audit và khóa lạc quan bằng `version`.
- **Backend:** `migrations/002-organization.sql`, `008-inspection-planning.sql`; module
  `inspection-planning`; các bảng `officers`, `inspection_plans`, `inspection_targets`,
  `inspection_schedules`, `inspection_reschedules`, `inspection_notices`,
  `inspection_planning_documents`; API `/api/inspection-plans*`, `/api/inspection-schedules`,
  `/api/inspections/:id/planning|schedule|notice|reschedules|lead-officer`. Quyền M06 kết hợp actor
  UC và scope đơn vị/cơ sở; file PDF/JPEG/PNG kiểm tra định dạng, kích thước và quyền tải.
- **Frontend (`pccc-FE`):** `/kiem-tra/ke-hoach`, `/kiem-tra/cuoc-kiem-tra`,
  `/kiem-tra/cuoc-kiem-tra/[id]`, `/kiem-tra/lich`; `inspection-planning-contract.ts`; màn hình lập
  kế hoạch, phân bổ chỉ tiêu, tạo hồ sơ/lịch, thông báo, popup dời lịch và lịch sử thay đổi.
- **Test:** `pccc-BE/test/inspection-planning.test.js` (3 test: kế hoạch/phân bổ và giới hạn tổng;
  luồng chọn cơ sở → hồ sơ → thông báo → dời lịch/history; 401/403/actor/scope).
- **Ghi chú:** Không hard-code chu kỳ kiểm tra hoặc công thức nợ KPI vì Q08/Q09 chưa chốt. Trường
  `carryover_count` giữ chỗ dữ liệu chuyển kỳ; việc tự động tính/chấp nhận nợ cần quyết định Q09.

### F06 — Khôi phục quyền quản lý kho văn bản sau tái cấu trúc (UC-DOC-02)

- **Mô tả:** Chỉ huy (A01) và Quản trị (A05) có nút và trang thêm/sửa văn bản khi có quyền M05
  tương ứng và scope được cấp; cán bộ khác chỉ tra cứu. Kiểm tra quyền ở cả frontend lẫn backend.
- **Backend:** Migration `008-legal-document-management-permissions.sql` bổ sung grant cho vai trò
  đang tồn tại, giữ tài khoản/scope/quyền khác và ghi audit. Seed mới cấp M05.create/edit cho A01.
  API tạo/sửa/upload xác thực vai trò, grant và scope không rỗng.
- **Frontend:** `/van-ban` và trang chi tiết hiển thị thao tác theo helper `canManageDocuments`;
  trang thêm/sửa và proxy dùng cùng quy tắc. Integration test định vị Next CLI qua module resolution
  để chạy trong workspace pnpm mới.
- **Test:** `pccc-BE/test/legal-documents.test.js` kiểm migration trên DB cũ, Chỉ huy scope đơn vị,
  thu hồi grant/scope và chặn vai trò khác; `tests/auth-integration.test.mjs` kiểm nút, form và API.

### F07 — Khóa tài khoản và chuyển giao phạm vi quản lý (UC-ADM-04)

- **Mô tả:** Admin khóa/mở tài khoản, chọn cán bộ cũ → khu vực/cơ sở (một phần hoặc toàn bộ) →
  cán bộ mới → xác nhận. Giao dịch cập nhật người phụ trách hiện tại, quyền truy cập trực tiếp,
  thu hồi phiên liên quan và giữ lịch sử/audit trước–sau.
- **Backend:** `009-account-transfers.sql`, `010-region-assignment-backfill.sql`;
  `account-transfer.service.js` và routes trong module administration. Chỉ A05, M01.view/edit và
  scope all; khóa tài khoản hiện hành/last admin bị chặn. Chi tiết và ánh xạ schema ở
  [pccc-BE/ACCOUNT_TRANSFERS.md](pccc-BE/ACCOUNT_TRANSFERS.md).
- **Frontend:** `/quan-tri/tai-khoan` dùng API thật để khóa/mở; `/to-chuc/phan-cong` có form chọn
  cán bộ/phạm vi, xác nhận và lịch sử thật. Menu ẩn các trang chỉ dành cho quản trị.
- **Test:** `pccc-BE/test/account-transfer.test.js` kiểm migration/seed, quyền 401/403, khóa/mở,
  chuyển một phần/toàn bộ, phạm vi, audit và transaction rollback; integration kiểm route/UI/API.
  UI QA trên database tách biệt kiểm xác nhận/hủy, chuyển liên tiếp, lịch sử, khóa/mở, thu hồi
  phiên, quyền A05/A06 và bộ lọc audit. Danh sách cán bộ làm mới ngay sau chuyển giao.
- **Giới hạn:** Schema hiện chưa có `users/officers/areas/officer_assignments`; dùng bảng hiện hữu.
  Scope rộng `region`/`unit`/`all` cần quản trị rà soát riêng sau chuyển giao; không có lịch chuyển
  tương lai.

### F08 — Trạng thái và lịch sử cơ sở (UC-FAC-08)

- **Người làm / branch:** Codex — `Facility-Status-&-History-Tracking`.
- **Mô tả:** Danh sách và chi tiết cơ sở đọc từ database. Thay đổi thông tin ghi audit trước/sau;
  thay đổi trạng thái ghi `facility_status_history` và audit trong cùng transaction. Timeline kết hợp
  hai nguồn, lọc theo loại thay đổi và khoảng thời gian, giữ người thực hiện và lý do.
- **Backend:** migrations `011-facility-status-history.sql`, `012-facility-violations.sql` và
  `013-facility-history-decision-reference.cjs` (tương thích database đã chạy bản cũ của `011`),
  module `facilities`; `GET /api/facilities/:id/status`,
  `/status-history`, `/changes`, `/timeline`; `PUT /api/facilities/:id` và `/status`. Đọc yêu cầu
  `M03.view` + data scope; sửa thông tin và trạng thái thường cần `M03.edit`; đình chỉ cần
  `M03.approve` hoặc Admin với quyền quản trị và số quyết định. Hoạt động lại sau đình chỉ chỉ Admin
  được phê duyệt rõ trong form, kèm bằng chứng khắc phục và số quyết định; hồ sơ M04 được cập nhật
  trong cùng transaction. `GET /api/violations` đọc các hồ sơ đình chỉ/hoạt động lại theo scope.
- **Frontend:** `/co-so` và `/co-so/[id]` dùng API thật; trang sửa tên/địa chỉ ghi lịch sử; chi tiết
  hiển thị trạng thái hiện tại, người thao tác, thời gian, trước/sau và bộ lọc timeline. `/vi-pham`
  đọc hồ sơ từ database và dẫn tới trang chi tiết/phê duyệt.
- **Test:** `pccc-BE/test/facility-history.test.js` kiểm lịch sử, audit, lọc, quyền, scope và
  chuyển trạng thái không hợp lệ; UI QA trên database tách biệt.
- **Giới hạn:** Hồ sơ M04 hiện tập trung vào vòng đời đình chỉ/hoạt động lại; chưa triển khai quản lý
  các loại vi phạm độc lập không dẫn tới đình chỉ.

### F09 — Trao đổi theo công việc (M07)

- **Database:** migration `014-task-messages.sql` tạo bảng công việc tối thiểu `tasks` và
  `task_messages`; FK tới `accounts` (repo chưa có `users`), index theo công việc/thời gian, xóa mềm.
  Seed tạo bảy công việc và hội thoại mẫu theo từng việc (13 tin nhắn), không ghi đè trao đổi đã có.
- **API:** danh sách/chi tiết công việc, danh sách tin nhắn có phân trang, gửi/sửa/xóa mềm. Mọi API
  kiểm quyền M07 và chỉ cho người giao/người được giao của công việc truy cập; sửa/xóa chỉ người gửi.
  Audit ghi thao tác, transaction giữ nhất quán khi ghi lỗi.
- **UI:** `/cong-viec/giao-viec` hiển thị công việc từ DB; `/cong-viec/giao-viec/[id]` hiển thị trao đổi,
  trạng thái tải/lỗi, form gửi và tự làm mới trang tin mới nhất mỗi 5 giây.
- **Giới hạn:** lịch và KPI vẫn là tính năng riêng chưa nối backend. Tin nhắn hiện chỉ
  giữa hai người tham gia, không có chat độc lập hoặc video call.

### F10 — Giao việc và theo dõi tiến độ (M07)

- **Database:** migration `015-task-assignment-progress.sql` thêm loại việc, hạn, tiến độ và thời gian
  cập nhật cho `tasks`; seed có bảy công việc mẫu với tiến độ/hạn. Seed chỉ backfill tiến độ/hạn
  của hai công việc mẫu cũ chưa từng được chỉnh sửa, không thay dữ liệu do người dùng cập nhật.
- **API:** `POST /api/tasks`, `GET /api/tasks/assignees`, `PUT /api/tasks/:id/progress`,
  `GET /api/tasks/:id/progress-history`. Chỉ A01/A02/A05 được giao trong phạm vi đơn vị/toàn hệ thống;
  người thực hiện cập nhật tiến độ. Người không tham gia không xem được công việc hoặc lịch sử.
  Audit và cập nhật dùng chung transaction. 100% là báo cáo tiến độ, chưa tự đóng công việc.
- **UI:** trang `/cong-viec/giao-viec` có form giao việc và danh sách tiến độ từ DB; trang chi tiết
  hiển thị hạn, tiến độ và lịch sử cập nhật cùng người thao tác.

### F11 — Mobile Web & Progressive Web App (UC-SYS-06, P2)

- **Người làm / branch:** Codex — `feature/mobile-web-pwa`.
- **Mô tả:** bổ sung manifest và biểu tượng cài đặt ứng dụng; tối ưu vùng an toàn, menu, form, nút chạm
  và bảng dữ liệu cho điện thoại. Không cache dữ liệu hoặc bật offline.
- **Backend:** dùng lại session cookie hiện có; production yêu cầu HTTPS và `COOKIE_SECURE=true`.
  API giữ nguyên authentication, RBAC và data scope; upload tài liệu vẫn qua API có kiểm tra quyền,
  định dạng và dung lượng.
- **Frontend:** `src/app/manifest.ts`, biểu tượng `public/icon.svg`, metadata iOS; sidebar sheet tự đóng
  sau điều hướng, input dùng cỡ chữ tránh auto-zoom iOS, vùng chạm lớn hơn và bảng cuộn ngang có thể focus.
- **Test:** `pccc-BE/test/mobile-web.test.js` kiểm unauthenticated 401, cookie bảo mật, login/API cùng origin,
  data scope và từ chối mutation khác origin.
- **Ghi chú:** PWA online-only; không có service worker vì không yêu cầu offline và không nên lưu cache
  dữ liệu nghiệp vụ. HTTPS phải được cấu hình tại môi trường triển khai.

### F12 — Hồ sơ nhân sự và tài liệu cơ sở (UC-FAC-03, UC-FAC-06)

- **Người làm / branch:** Codex — `feature/facility-profile-document-management`.
- **Mô tả:** quản lý người đứng đầu và nhân sự theo từng cơ sở; một cơ sở chỉ có tối đa một người
  đứng đầu đang hoạt động. Việc thay người đứng đầu giữ hồ sơ cũ và audit. Tài liệu chung hoặc tài
  liệu gắn nhân sự được lưu ở kho riêng ngoài thư mục public; database chỉ giữ metadata và khóa
  đường dẫn, mọi lượt xem/tải đều qua API kiểm quyền.
- **Backend:** migration `018-facility-profile-documents.sql` tạo `facility_personnel` và
  `attachments`; module `facilities` bổ sung API `/api/facilities/:id/personnel*` và
  `/api/facilities/:id/attachments*`. Đọc cần `M03.view`, ghi/upload cần `M03.edit`, đồng thời lọc
  data scope cơ sở. File PDF/JPEG/PNG được kiểm tra nội dung, giới hạn bởi
  `FACILITY_ATTACHMENT_MAX_BYTES`, lưu tên ngẫu nhiên và không lộ đường dẫn vật lý.
- **Frontend:** `/co-so/[id]` có tab “Nhân sự cơ sở” và “Hồ sơ & tài liệu”, hỗ trợ thêm/sửa hồ sơ,
  đổi người đứng đầu, liên kết file với nhân sự, xem/tải file, cùng loading/error/empty state.
- **Test:** `pccc-BE/test/facility-profile-documents.test.js` (3 test nhóm: migration/constraint;
  CRUD nhân sự/version/audit/quyền/scope; upload/định dạng/kho riêng/xem-tải an toàn).
- **Ghi chú:** bộ trường hồ sơ và tên loại tài liệu vẫn để nhập linh hoạt vì Q04 chưa được chốt;
  không hard-code thời hạn chứng nhận. Chưa cung cấp xóa vật lý để bảo toàn lịch sử.

### F13 — Facility Management (UC-FAC-01, UC-FAC-02)

- **Người làm / branch:** Codex - `feature/facility-management`.
- **Mô tả:** Tái sử dụng bảng `facilities` và dữ liệu mẫu hiện có; tạo mới, cập nhật tên/địa chỉ, xem chi tiết, tìm kiếm và lọc theo khu vực/trạng thái. Phát hiện trùng theo tên + địa chỉ không phân biệt dấu; không hard-delete.
- **Backend:** Migration `019-facility-management.sql` bổ sung index; `GET /api/facilities/options`, `POST /api/facilities`, `GET /api/facilities` (lọc khu vực/cán bộ/trạng thái) và `GET`/`PUT /api/facilities/:id`. Create yêu cầu `M03.create`, list/detail yêu cầu `M03.view`; scope được áp dụng ở truy vấn. Tạo mới/cập nhật ghi audit; trạng thái tiếp tục dùng luồng lịch sử hiện có.
- **Frontend:** `/co-so` dùng API thật với bộ lọc/phân trang; `/co-so/them` gửi form tới API; chi tiết và sửa tiếp tục dùng dữ liệu backend.
- **Test:** `pccc-BE/test/facilities.test.js` kiểm tra tạo mới, validation, duplicate, audit, scope, filter và quyền.
- **Ghi chú:** Schema hiện tại chỉ lưu tên, địa chỉ, khu vực, cán bộ và trạng thái. Các thuộc tính mock như diện tích, số tầng, thông tin liên hệ và lịch kiểm tra không được giả lập là đã lưu.

### F14 — Chuyển database từ SQLite sang PostgreSQL (hạ tầng, phục vụ deploy)

- **Người làm / branch:** Claude Code — `feature/postgresql-migration`.
- **Mô tả:** Backend chuyển từ `node:sqlite` sang PostgreSQL để deploy được trên hosting không có ổ đĩa lưu lâu dài (database ở Neon/Supabase...). Nghiệp vụ, API và quyền không đổi.
- **Backend:** `src/core/database.js` viết lại: API async `prepare().get/all/run`, `exec`, `transaction` (AsyncLocalStorage + savepoint, một transaction ghi tại một thời điểm như `BEGIN IMMEDIATE`), tự đổi `?` sang `$n`, BIGINT/NUMERIC trả về number và boolean trả về 1/0. `DATABASE_URL` nhận `postgresql://...` hoặc thư mục PGlite (mặc định `./data/pccc-pg`, local không cần cài PostgreSQL). 28 migration SQLite thay bằng `migrations/001-postgresql-baseline.sql` (66 bảng, trigger append-only, view, hàm `fold`/`search_text`/`instr`, `citext` cho cột không phân biệt hoa thường). Toàn bộ service/route/seed/script chuyển sang `async/await`; script seed M09 dùng thư mục `incidents-demo-db`.
- **Frontend:** Không đổi (chỉ bỏ biến PostgreSQL thừa trong `.env.example`).
- **Test:** 160 test backend PASS trên PGlite và trên PostgreSQL 16 (`PCCC_TEST_DATABASE_URL`); `pnpm test:integration` và `tests/incidents-integration.test.mjs` PASS. Bỏ 5 test chỉ kiểm tra đường nâng cấp giữa các migration SQLite cũ.
- **Ghi chú:** Không chuyển dữ liệu từ file SQLite cũ (chỉ có dữ liệu demo; chạy lại `pnpm migrate` + `pnpm seed`). File upload (tài liệu cơ sở/sự cố) vẫn lưu trên ổ đĩa backend; hosting không có ổ đĩa bền sẽ mất các file này khi restart.

### F15 — Kiểm thử báo cáo, deadline, notification và Dashboard (UC-RPT-01..06, UC-SYS-02/03) — đang kiểm chứng

- **Người làm / branch:** Codex — `test/report-deadline-notification-dashboard`.
- **Mô tả:** Bổ sung kiểm thử API end-to-end cho tạo yêu cầu, deadline, nhắc việc, nộp/tải file, hoàn thành, lịch định kỳ và đối chiếu số liệu Dashboard với nguồn dữ liệu; mở rộng kiểm tra nội dung XLSX theo bộ lọc.
- **Backend/Test:** `pccc-BE/test/report-workflow.test.js`; mở rộng `pccc-BE/test/report-export.test.js`; ma trận, trạng thái và bước retest ở `pccc-BE/REPORT_DEADLINE_TEST_REPORT.md`.
- **Kết quả xác minh:** 20/20 test trong bốn suite liên quan PASS; `pnpm format:check` và `pnpm --filter pccc-be check` PASS. UI và mở file bằng ứng dụng văn phòng/PDF chưa kiểm thủ công.
- **Giới hạn:** Chưa chạy kiểm thử trình duyệt hoặc mở file bằng ứng dụng văn phòng/PDF; nhắc deadline hiện được refresh khi API notification được gọi, không xác minh scheduler nền. Dashboard hiện thống kê cơ sở/cán bộ/khu vực, không thống kê báo cáo.

### F16 — Sửa lỗi kiểm thử vi phạm và khắc phục (UC-VIO-01..05)

- **Mô tả:** Sửa bốn lỗi phát hiện trong bộ QA DOC/VIO: khôi phục cơ sở khi còn đình chỉ ở phân hệ khác, sửa quyết định của hồ sơ đã hoàn thành, cán bộ theo dõi không tồn tại và thiếu lịch sử trạng thái cơ sở.
- **Backend:** `core/violations.js` kiểm cán bộ khi tạo/đổi phân công, khóa sửa quyết định sau completed, ghi audit/lịch sử cơ sở trong cùng transaction và chỉ xét quyết định chưa đóng khi lấy trạng thái cần khôi phục. `facility-history.service.js` chặn khôi phục từ M03 khi còn đình chỉ M04; M04 không tự đóng hồ sơ đình chỉ M03.
- **Test:** `test/violations-regression.test.js` bổ sung 7 test cho bốn lỗi, chu kỳ đình chỉ mới, nhiều hồ sơ, quyền/scope và rollback khi audit lỗi. Bộ QA `qa/doc-vio/run.mjs`: 34 case HTTP. Kết quả review mới nhất ở `qa/doc-vio/Review_16_11.md`; báo cáo retest cũ giữ làm lịch sử.
- **Giới hạn:** Không migration hoặc chỉnh sửa dữ liệu cũ; mã cán bộ không hợp lệ đã lưu trước đây không tự được sửa. Không đổi ma trận quyền hay quy tắc phạm vi cán bộ chưa chốt. Kết quả UI thủ công và nguồn từng testcase nằm trong `qa/doc-vio/handoff`; build còn cảnh báo dependency Next.js, chưa merge/nghiệm thu.

## 7. Quy tắc khi làm feature

Bắt buộc với mọi feature mới (người hoặc AI agent):

1. **Cập nhật PROJECT.md** trong cùng branch/PR: thêm một mục `### Fxx — <Tên> (<UC>, <mã Jira>)`
   vào cuối §6, cập nhật §5 nếu trạng thái thay đổi, cập nhật §3 nếu thêm file/thư mục quan trọng.
2. **Viết unit test cho feature:**
   - Backend: file `pccc-BE/test/<feature>.test.js` dùng `node:test` + `node:assert/strict`, DB
     `openDatabase(":memory:")` + `seedDemo`, theo mẫu `fixture()` trong
     `pccc-BE/test/search-dashboard.test.js`.
   - Tối thiểu phải có: luồng chính đúng; validate input/edge case; **chưa đăng nhập → 401, thiếu
     quyền → 403**; **không trả dữ liệu ngoài scope**; audit nếu feature có mutation quan trọng.
   - Bug fix phải có regression test. Không sửa test để che bug (RULES R-1001..R-1005).
3. **Chạy test thật** (`pnpm test`, cùng lint/typecheck/build nếu đụng frontend) và ghi kết quả vào
   báo cáo; chưa chạy thì ghi `NOT RUN`, không ghi `PASS`.

Mẫu mục nhật ký:

```markdown
### Fxx — <Tên feature> (<UC-...>, <SCRUM-xx>)

- **Người làm / branch:** <tên> — `<branch>`
- **Mô tả:** <làm gì, quy tắc nghiệp vụ áp dụng>
- **Backend:** <migration, module, API, quyền yêu cầu>
- **Frontend:** <route, component>
- **Test:** `<file test>` (<số test>: <nội dung chính>)
- **Ghi chú:** <giả định, điểm cần xác nhận, giới hạn>
```

### F14 — Sửa hồ sơ PCCC, chứng nhận và liên kết tra cứu (UC-FAC-04/05, UC-SYS-01)

- Nhánh `Khai/fix-bug-facilities-certificates-search`, từ main `b2f425f`.
- Migration `002-facility-conditions-certificates.sql`: nội dung điều kiện PCCC, ngày cấp chứng nhận, constraint thứ tự ngày.
- `PUT /api/facilities/:id/conditions`: M03.edit + M03.view + data scope, validation 10.000 ký tự, transaction và audit trước/sau. Đọc qua GET hồ sơ hiện có.
- UI chi tiết cho phép lưu điều kiện theo hồ sơ; không tự chuẩn hóa checklist pháp lý vì URD còn cần xác nhận. Ngày cấp chứng nhận được lưu trong hồ sơ nhân sự; trạng thái dựa trên ngày hết hạn nhập tay, theo ngày Việt Nam, không tự gán thời hạn.
- Tra cứu cơ sở có liên kết mở chi tiết, giữ kiểm quyền tại trang/API đích.
- Test hồi quy: facilities.test.js và facility-profile-documents.test.js.

### F15 — Retest UI và giới hạn tài nguyên backend tests

- `pnpm test` giới hạn 2 test worker chạy song song, tránh khởi tạo quá nhiều PGlite/WASM đồng thời theo số CPU.
- Fixture Export 5.001 cơ sở dùng PostgreSQL generate_series thay vì 5.001 lời gọi async; giữ nguyên dữ liệu và assertion giới hạn 413/history rỗng.
- Browser production + PGlite cô lập: điều kiện PCCC lưu/reload; chứng nhận ngày cấp + còn hạn/hết hạn sau sửa/reload; tra cứu CS001 → bấm kết quả → đúng chi tiết.

### F17 — Sửa lỗi Mobile Compatibility & Release Smoke Testing (UC-SYS-06, BUG-018..023)

- **Người làm / branch:** Bảo Hồ — `fix/mobile-compatibility-release-smoke`
- **Mô tả:** Khắc phục 6 phát hiện từ đợt kiểm thử Mobile Compatibility (`360×800`, `390×844`, `768×1024`) và Release Smoke Testing E2E: nâng bản vá bảo mật Next.js `16.4.6` kèm `--webpack` cho `pnpm build` ổn định trên Windows; đồng bộ hiển thị menu Sidebar và `canVisit()` với quyền `M03`/`M04`/`M09` (ẩn các mục chưa cấp quyền thay vì dẫn tới `/khong-co-quyen`); đảm bảo cỡ chữ trường nhập/chọn ≥ `16px` trên viewport di động (`< 640px`) tránh iOS Safari auto-zoom; thay thế hộp thoại `window.prompt` liên tiếp và input tải tệp thô ở `/vi-pham` bằng `Dialog` form tiếng Việt chuẩn; ẩn dấu phân cách breadcrumb thừa trên màn hẹp và chuẩn hóa chữ viết tắt Avatar; loại trừ `.next-*/**` trong ESLint và đồng bộ mô tả API trong Test Plan.
- **Backend:** Không đổi mã runtime hay dữ liệu seed (bảo toàn 100% hành vi fallback `GET /api/violations` của `F08` và ràng buộc `M09` chưa cấp mặc định).
- **Frontend:** `pccc-FE/package.json`, `pccc-FE/src/lib/auth-contract.ts`, `pccc-FE/src/components/layout/app-sidebar.tsx`, `pccc-FE/src/components/layout/app-header.tsx`, `pccc-FE/src/components/forms/legal-document-editor.tsx`, `pccc-FE/src/app/globals.css`, `pccc-FE/src/app/(app)/vi-pham/vi-pham-client.tsx`, `eslint.config.mjs`, `docs/Test_Plan_Test_Cases_PCCC.md`.
- **Test:** mở rộng `pccc-BE/test/mobile-web.test.js` và `tests/auth-integration.test.mjs`; chạy lại toàn bộ suite backend, integration, quét trình duyệt mobile 3 mức viewport và 8 luồng Release Smoke E2E.
- **Ghi chú:** Ma trận quyền chính thức Q02 vẫn chờ phê duyệt; `BACKEND_URL` trong `next.config.ts` cần được cấu hình ngay tại bước `next build` khi triển khai.
