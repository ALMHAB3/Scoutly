# Scoutly design handoff for Claude Code

Paste this to Claude Code at the repo root, together with the two files next to it
(`scoutly-design-tokens.json`, `scoutly-login-scene.svg`).

## Prompt to paste

```
اقرأ SCOUTLY_DESIGN_HANDOFF.md وملف design tokens ثم طبّق الهوية الجديدة على مشروع Scoutly.
قبل أي تعديل: افحص المشروع (الإطار المستخدم، ملف الثيم/الألوان الحالي، شاشة تسجيل الدخول) واعرض عليّ خطة قصيرة.
ثم نفّذ بالترتيب:
1. استبدل ألوان الثيم القديمة (النيلي #1F2A7A وما حوله) بالـ tokens الجديدة في مكان واحد مركزي، وليس في كل شاشة.
2. أعد بناء شاشة تسجيل الدخول حسب المواصفات أدناه.
3. استخدم مهارة unslop (heydamir/unslop) في أي عمل تصميم لاحق.
لا تغيّر المنطق أو الـ API. اعمل على فرع جديد باسم design/libya-identity ولا تدمج.
```

## Identity

Libya as a place to explore: Mediterranean sea, sand and stone, terracotta roofs, a yellow tour bus.
The app chrome stays quiet (sand-white, white, graphite text). Colour lives in one primary and in the illustration.

## Tokens

See `scoutly-design-tokens.json`. Summary:

| Role | Hex |
|---|---|
| primary | `#0E5A67` (hover `#0B4B56`) |
| secondary | `#B24C2A` |
| accent | `#E8A12F` with text `#2A1F0F` |
| background | `#FBF6EA` |
| surface | `#FFFFFF` |
| field | `#F4F5F8` |
| text / secondary / muted | `#1E2430` / `#3A3F52` / `#5B6070` |
| success | `#2F6B4A` |

Rules: one primary per screen, no gradients between hues, no glows, borders are 10% text-colour hairlines.
Contrast checked: primary on white 7.8:1, text on background 14.4:1, muted on background 5.8:1.

## Type and spacing

- Font: IBM Plex Sans Arabic, weights 400 and 500 only. Title 28/38, body 15, labels 14, button 16.
- 4px grid. Page padding 24. Field gap 12. Touch targets at least 44.
- Radii: controls 12, bottom sheet 28 on the top corners.
- Icons: 20px, 1.5 stroke, muted colour (lucide style: mail, lock, eye, eye-off).

## Login screen (390 x 844, RTL, lang ar)

1. Top 440px: the illustration `scoutly-login-scene.svg`, full width, no overlay.
   It is an isometric view: Al Nasr style avenue with a yellow bus, the royal palace in Dahra,
   white houses, sea and harbour, camel herd at the bottom. Treat it as a static asset (SVG or exported PNG @2x/@3x).
2. Bottom sheet starting near y = 412, white, radius 28 on top, padding 28 24 32:
   - Title, two lines, 28/38, weight 500: line 1 `سجّل دخولك` in text colour, line 2 `واستكشف ليبيا` in primary.
   - Email field (52 high, radius 12, field background, hairline border, mail icon at the start/right, placeholder `البريد الإلكتروني`).
   - Password field (same, lock icon at start, eye toggle at the end/left, 44x44 touch target, placeholder `كلمة المرور`).
   - Row: checkbox `تذكّرني` (start) and link `نسيت كلمة المرور؟` (end), primary colour, 14/500.
   - Button `تسجيل الدخول`: 52 high, radius 12, primary background, white text 16/500. Hover/press: `#0B4B56`.
   - Footer line: `ليس لديك حساب؟` + link `أنشئ حسابًا` (primary, 500). Min height 44.
3. States: focus on a field = primary border + white background; visible focus ring (2px primary, 2px offset) for keyboard users.
4. No drag handle, no emoji, no exclamation marks, no trailing periods on short strings.

## Other screens

Apply the same tokens everywhere: background `#FBF6EA`, cards white, primary for the main action,
accent only for small badges, secondary for warm highlights. Use the illustration style (flat isometric, soft neutral shadows)
for empty states and onboarding, not for dense screens.

## Notes

- The illustration shows the Royal Palace in Dahra, Tripoli. Its facade and surroundings are simplified, not an exact replica.
- The street layout came from the real plan around the palace; no Google Maps imagery is reproduced.
- If the project is Flutter, put the tokens in `ThemeData`/a `ColorScheme`; if React Native or web, a single `theme` module or CSS variables.
