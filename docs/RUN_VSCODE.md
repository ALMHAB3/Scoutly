# تشغيل Scoutly على Visual Studio Code

المشروع جزآن يعملان معًا: **الخادم** (Java، في مجلد `backend`) و**التطبيق** (Flutter، في المجلد الرئيسي). شغّل الخادم أولًا، ثم التطبيق.

## 1. ثبّت البرامج مرة واحدة

| البرنامج | الإصدار | المصدر |
|---|---|---|
| Visual Studio Code | الأحدث | code.visualstudio.com |
| Flutter SDK | ‏3.44 أو أحدث | docs.flutter.dev/get-started |
| JDK (Java) | ‏25 أو أحدث | adoptium.net (Temurin 25) |
| Google Chrome | الأحدث | google.com/chrome |
| Android Studio | للتشغيل على أندرويد فقط | developer.android.com/studio |

للتأكد، افتح نافذة أوامر جديدة وشغّل:

```bash
flutter doctor
```

```bash
java -version
```

## 2. افتح المشروع

1. فك الضغط في مسار قصير بأحرف إنجليزية ودون مسافات، مثل `C:\dev\scoutly`.
2. في VS Code اختر **File ثم Open Folder** وافتح مجلد `scoutly` نفسه، الذي يحتوي `pubspec.yaml`.
3. وافق على تثبيت الإضافات المقترحة: **Flutter** و**Extension Pack for Java**.
4. من **Terminal ثم New Terminal** شغّل:

```bash
flutter pub get
```

انتظر حتى تنتهي إضافة Java من تحميل المشروع. يستغرق ذلك دقائق في المرة الأولى.

## 3. اضبط الخادم

الإعدادات في الملف `backend/.env`. إن لم يكن موجودًا فانسخ `backend/.env.example` وسمِّ النسخة `.env`. لا ترفع هذا الملف إلى GitHub ولا ترسله لأحد.

**قاعدة البيانات مطلوبة، ولا يبدأ الخادم دونها.** من Supabase اضغط **Connect**، واختر **Session pooler**، ثم املأ:

```dotenv
SUPABASE_DB_URL=jdbc:postgresql://عنوان-الخادم-هنا:5432/postgres?sslmode=require
SUPABASE_DB_USER=postgres.رمز-المشروع
SUPABASE_DB_PASSWORD=كلمة مرور قاعدة البيانات
```

- يبدأ العنوان بـ `jdbc:postgresql://`، ولا يحتوي اسم المستخدم ولا كلمة المرور.
- إن كان في كلمة المرور الرمز `\` فاكتبه مرتين.
- الاتصال المباشر (`db.….supabase.co`) لا يعمل على كثير من الشبكات المنزلية، فاستعمل Session pooler.

> **تنبيه:** هذه هي قاعدة البيانات الحقيقية نفسها. كل حجز أو تعديل أو حذف تجريه من جهازك يظهر في النسخة المنشورة.

باقي المفاتيح اختياري، وكل مفتاح فارغ يعطّل ميزته فقط:

| المفتاح | ما يتعطل دونه |
|---|---|
| `MAIL_ENABLED=true` مع `SMTP_USERNAME` و`SMTP_PASSWORD` و`PASSWORD_RESET_HMAC_SECRET` | إنشاء حساب جديد واستعادة كلمة المرور. الدخول بحساب موجود يعمل |
| `PASSPORT_RSA_PRIVATE_KEY` | حفظ الجوازات وحجز مقاعد الطيران |
| `GEMINI_API_KEY` | المساعد الذكي |
| `OPENTRIPMAP_API_KEY` | المعالم السياحية من الإنترنت |
| `SERPAPI_KEY` | البحث عن الأماكن في الخريطة |
| `GOOGLE_PLACES_API_KEY` | تقييمات الفنادق |
| `GEOAPIFY_API_KEY` | البحث عن المطارات والمدن |

- **مفتاح الجوازات:** ضع المفتاح نفسه المستعمل في النسخة المنشورة، في سطر واحد مع `\n` مكان نهاية كل سطر، أو اتركه فارغًا. مفتاح مختلف يحفظ جوازات لا تستطيع النسخة المنشورة قراءتها.
- **الدفع:** `PAYMENT_MODE=simulator` يعني دفعًا تجريبيًا لا يخصم شيئًا. اتركه كذلك على جهازك.

## 4. شغّل

افتح **Run and Debug** (‏`Ctrl+Shift+D`)، ثم اختر من القائمة واضغط `F5`:

1. **Scoutly - server (Java API)** وانتظر السطر `Started ScoutlyApiApplication`.
2. **Scoutly - Chrome (local API)** بعد ذلك. أول تشغيل يستغرق دقيقة أو أكثر.

| أين تريد التطبيق | الإعداد |
|---|---|
| متصفح Chrome | `Scoutly - Chrome (local API)` |
| نافذة ويندوز (يحتاج Visual Studio مع Desktop development with C++) | `Scoutly - Windows (local API)` |
| محاكي أندرويد | اختر المحاكي من الشريط السفلي، ثم `Scoutly - Android emulator (local API)` |
| هاتف أندرويد موصول بالكابل | اختر الهاتف من الشريط السفلي، ثم `Scoutly - phone (asks for the API address)` |

**للهاتف:** اكتب عنوان حاسوبك في الشبكة نفسها، مثل `http://192.168.1.10:8080/api` (من الأمر `ipconfig`)، واسمح بالمنفذ 8080 في جدار الحماية. أو اكتب عنوان النسخة المنشورة `https://…/api`، وعندها لا تحتاج إلى تشغيل الخادم على جهازك.

## 5. إن ظهرت مشكلة

| ما يظهر | الحل |
|---|---|
| `Connection refused` أو `UnknownHostException` عند بدء الخادم | راجع `SUPABASE_DB_URL` واستعمل Session pooler |
| `password authentication failed` | راجع كلمة المرور، وأن المستخدم بالشكل `postgres.رمز-المشروع` |
| `Port 8080 was already in use` | الخادم يعمل في نافذة أخرى، فأوقفها أولًا |
| `release version 25 not supported` | ثبّت JDK 25، ثم أعد فتح VS Code |
| لا يظهر إعداد الخادم أو `ScoutlyApiApplication` غير موجود | انتظر انتهاء إضافة Java، أو شغّل `Java: Clean Java Language Server Workspace` من `Ctrl+Shift+P` |
| التطبيق يفتح في Chrome ولا تصل البيانات | شغّله من الإعداد نفسه لا بأمر آخر، فالخادم يقبل المنفذ 5500 فقط (`CORS_ALLOWED_ORIGINS`) |

لتشغيل الخادم من نافذة أوامر بدل VS Code، ثبّت Maven ثم شغّل من مجلد `backend`:

```bash
mvn spring-boot:run
```

لتشغيل اختبارات التطبيق:

```bash
flutter test
```
