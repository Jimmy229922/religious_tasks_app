---
name: project-memory
description: >-
  Persistent project architecture and decision memory for Rafiq Al-Muslim
  (religious_tasks_app). Activate when starting broad architectural work,
  checking cross-module dependencies, or concluding a feature/migration so
  PROJECT_MEMORY.md stays accurate.
---

# ذاكرة مشروع «رفيق المسلم»

## متى تُستدعى هذه المهارة؟
1. عند بداية مهمة تمس أكثر من طبقة (Flutter + Android + Supabase + Telegram) أو عند السؤال عن تاريخ قرار معماري سابق.
2. بعد إتمام أي Migration جديد في `supabase/migrations/` أو Edge Function جديدة في `supabase/functions/` أو تغيير جوهري في `lib/features/` أو `admin_dashboard/`.

## قواعد الاستخدام
1. اقرأ [PROJECT_MEMORY.md](../../../PROJECT_MEMORY.md) أولاً لاختصار الفحص ومعرفة القنوات والدوال المعتمدة.
2. **التحقّق قبل الاستناد:** لا تعتمد على سطر في الذاكرة كبديل عن فحص الكود الحالي عند التعديل؛ تأكد من الأسطر الفعلية قبل كتابة أي Patch.
3. **تحديث منضبط:** عند تحديث [PROJECT_MEMORY.md](../../../PROJECT_MEMORY.md)، حافظ على الإيجاز واذكر فقط أسماء الملفات والدوال والجداول والـ RPCs المؤكدة، ولا تُدرج أبداً أي مفاتيح أو أسرار.
