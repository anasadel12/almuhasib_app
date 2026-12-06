# تطبيق المحاسب الذكي (Al-Muhasib Pro)
**تطوير المهندس أنس عادل**

تطبيق محاسبي ومخزني **يعمل بالكامل بدون إنترنت (Offline-First)** بواجهة عربية (RTL) مبني بـ **Flutter** لنظام **Android (APK)**، مع حماية متقدمة ضد الاختراق وتشفير كامل للبيانات والنسخ الاحتياطية، ومُعدّ للبناء السحابي التلقائي عبر **GitHub Actions** دون الحاجة لتثبيت أي SDK على جهازك المحلي.

---

## استخراج ملف الـ APK سحابياً عبر GitHub Actions (بدون تحميل أي SDK محلياً)

1. أنشئ مستودعاً (Repository) جديداً على حسابك في **GitHub** (عام أو خاص).
2. ارفع محتويات المجلد `D:\almuhasib_app` إلى المستودع:
   ```powershell
   cd D:\almuhasib_app
   git init
   git add .
   git commit -m "Initial AlMuhasib Pro cloud build setup"
   git branch -M main
   git remote add origin https://github.com/USERNAME/REPO_NAME.git
   git push -u origin main
   ```
   *(أو عبر برنامج GitHub Desktop / رفع الملفات من المتصفح).*
3. انتقل في موقع GitHub إلى تبويب **Actions**:
   - سيعمل سير العمل **Build Hardened Release APK** تلقائياً على خوادم GitHub السحابية (Ubuntu + Java 17 + Flutter Stable + Android SDK).
   - كما يمكنك تشغيله يدوياً في أي وقت بالضغط على **Run workflow** وكتابة اسم التطبيق الخارجي الذي تريده مباشرة في الحقل المخصص!
4. بعد انتهاء البناء (حوالي 4-6 دقائق)، افتح المهمة المكتملة وانزل إلى قسم **Artifacts** واضغط على **`AlMuhasibPro-APK`** لتحميل ملف:
   - `AlMuhasibPro-universal-release.apk` (يعمل على جميع أجهزة أندرويد مباشرة)
   - بالإضافة إلى نسخ Split-per-ABI الأصغر حجماً (`arm64-v8a`, `armeabi-v7a`, `x86_64`).

---

## تغيير اسم التطبيق واللوجو من الداخل والخارج
- **من داخل التطبيق**: من تبويب **الأمان والنسخ -> تخصيص اسم التطبيق والشعار** غيّر الاسم واختر الشعار من معرض الهاتف (ينعكس فوراً في الواجهة، شاشة القفل، وفواتير PDF).
- **من خارج التطبيق (أيقونة واسم التطبيق على شاشة الهاتف)**:
  - ضع شعارك في `branding/logo.png` وعدّل `branding/app_branding.json` ثم ارفع التعديل إلى GitHub، أو أدخل الاسم الجديد مباشرة من زر **Run workflow** في GitHub Actions.

---

## تثبيت مفتاح التوقيع (اختياري ومهم عند تفعيل Google Drive)
يقوم GitHub Actions تلقائياً بتوليد شهادة توقيع Release في كل بناء إذا لم تُضف أسراراً. أما إذا أردت **ثبات توقيع التطبيق عند التحديثات** وربط **Google Drive**:
1. أضف هذه الأسرار في مستودع GitHub (`Settings -> Secrets and variables -> Actions`):
   - `KEYSTORE_BASE64` (محتوى ملف `.jks` محوّلاً لـ Base64)
   - `KEY_ALIAS`
   - `KEYSTORE_PASSWORD`
   - `KEY_PASSWORD`
2. انسخ بصمة **SHA-1** المطبوعة في سجل GitHub Actions (`Configure Release Keystore Signing`) وأضفها في **Google Cloud Console -> OAuth 2.0 Client ID (Android)** لحزمة `com.almuhasib.pro`.

---

## طبقات الحماية والأمان المدمجة
1. **تشفير قاعدة البيانات (`SQLCipher AES-256`)** بمفتاح عشوائي مخزن في **Android Keystore**.
2. **قفل التطبيق ومكافحة التخمين**: تجزئة الرمز بـ **PBKDF2-HMAC-SHA256** (20,000 دورة) + حظر مؤقت تصاعدي + بصمة الإصبع/الوجه + قفل تلقائي.
3. **منع التجسس والهندسة العكسية**: `FLAG_SECURE` لمنع لقطات وتسجيل الشاشة، فحص Root/Debug، تعطيل `allowBackup` وHTTP غير المشفر، وتعمية الكود بـ **R8/ProGuard** و`--obfuscate`.
4. **نسخ احتياطي مشفر (`.almbak`)**: تشفير **AES-256-CBC + HMAC-SHA256** للنسخ المحلية (بدون إنترنت) وللرفع والاستعادة من **Google Drive**.
