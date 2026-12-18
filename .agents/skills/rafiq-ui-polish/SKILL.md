---
name: rafiq-ui-polish
description: >-
  Visual design, RTL layout, and 60fps performance standards for Rafiq Al-Muslim
  (Flutter screens and admin_dashboard web UI). Activate when crafting or
  reviewing UI layouts, cards, bottom sheets, or dashboard components.
---

# معايير جودة التصميم والأداء — «رفيق المسلم»

## 1. تطبيق Flutter (تأكيد الأداء والجمال)
- **الهوية البصرية:** أخضر زمردي داكن (`#061512` / `#0A2922` / `#0E201A`) مع لمسات ذهبية (`#D4AF37` و`#FDE68A`) في البطاقات والحدود، وخط `Cairo` للعربية عبر `GoogleFonts.cairo`.
- **اتجاه الواجهة:** التأكد من `Directionality(textDirection: TextDirection.rtl, ...)` ودعم `SafeArea` مع `SystemUiMode.edgeToEdge` في جميع الشاشات والألواح.
- **منع التهنيج (60fps+):**
  - عدم إجراء حسابات أو قراءات I/O أو تحميل ملفات ثقيلة داخل `build()`.
  - استخدام `RepaintBoundary` حول الرسومات المتحركة أو الكانفاس، و`ListView.builder` / `GridView.builder` للقوائم.
  - الالتزام بعدم وضع نصوص مشفّرة خارجة عن سياق الموديول، ومراجعة أي شاشة مع `AppRouteTracker` لو لزم.

## 2. مكتب الإدارة على الويب (`admin_dashboard/`)
- تصميم عربي `dir="rtl"` خفيف بدون أي تبعية بناء (`No bundler`) يعمل مباشرة من `index.html` أو أي خادم ويب.
- منع إرسال أو تخزين أي أسرار إدارية في `app.js`؛ كل طلبات البيانات تمر عبر `admin-dashboard-api` برمز جلسة التليجرام المؤقت.
- توفير تصفية سريعة، شارات حالة واضحة، وزر نسخ أحادي الضغط للتقارير التقنية جاهزاً للّصق مباشرة.
