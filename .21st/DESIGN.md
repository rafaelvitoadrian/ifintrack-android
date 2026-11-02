# IFINTRACK mobile design

Flutter / Material 3. The sources of truth are `flutter_app/lib/theme.dart` and the three supplied images in `referensi/`.

Use the IFINTRACK leaf and initial i silhouette, gold growth arrow, green (#154734 / #2E8B6F), cream (#F8F7F2), and bundled Poppins 400/600. Keep the navy and amber dark theme from the showcase. Cards grow with text and fill their available width; decorative art paints across the real card bounds. Use safe areas and a comfortable touch target.

Load tab contents only when opened, preserve visited states, deduplicate in-flight reads and bound account caches. The mobile navigation excludes Integration, Daily Schedule, Audit, Upload File, and API Documentation. Navigation and write controls follow the same permission profiles as web React.

21st catalog retrieval failed during this run; the CLI search also required sign-in. Existing Flutter primitives are reused without adding React or image dependencies.

23 October 2026 refinement: login uses the green vector background across the entire viewport, with connection settings collapsed and no footer tagline/IP. All wallet cards reuse HeroCard so backgrounds paint edge to edge inside their rounded bounds. More-menu icons have equal 44 px containers, two-tone colors and consistent spacing. The leaf mark uses mint highlights and a gold glow, retaining the supplied brand rather than adopting another company's logo. Transaction periods use day, Monday–Sunday week, month, year and inclusive custom dates; category chips wrap and search within the selected income/expense direction.

Chat refinement: follow `referensi/chatbot/detail process.jpeg` with a compact activity disclosure opening a rounded bottom sheet, fixed title/copy/close controls, independently scrolling process cards, observed operation details and elapsed durations. Retain cream/green and navy/amber themes. Answers use selectable Markdown, user bubbles align right, and proposals have explicit approve/reject controls. Never display raw model reasoning, secrets, or invented command execution as activity.

28 October 2026: report follows referensi/report with cash-flow bars, calendar period selection and stepping, category donuts with readable legends, category drilldown, daily averages, previous three-calendar-month averages and trends. Use the existing native Flutter cards, icons and colors. Narrow screens stack the income/expense sections. Do not invent opening balances. Bank notification review uses a scrollable bottom sheet, explicit direction/account/category choices, local draft save, and visible uncertainty/duplicate warnings. Android background reminders open review on tap; no overlay permission is used.

29 October 2026 readability fix: centered 22px icons in equal 44px tiles, no corner dots; category cards use 16px padding and 12px gaps. Transaction amounts use full-width 18px semibold text with tabular figures, descriptions below, and date-group headings. Preserve font scaling rather than shrinking currency in trailing ListTile slots. Use semantic wifi/transfer/other category glyphs. 21st search Badge/Payments Table informed metadata separation; reuse native Flutter primitives. CLI review recognizes no Dart files, so use Flutter analysis, responsive interaction tests and rendered previews for verification.

29 October 2026 v1.4.0: finite perspective motion on login mark and active balance,240ms touch/settle, reduced-motion/TickerMode aware, no idle loops. Use native transforms and cached vector art. Bound account/category/bank/report-category page allocations30, lazy chat bubbles,48px touch targets. API Logging permission controls diagnostic UI everywhere; preference flags never grant permission.
