# 🐱 Purrload — Smart Browser Video Downloader

نزّل أي فيديو من المتصفح بضغطة واحدة.
Download videos from almost any website with a single click.

Purrload = تطبيق macOS في شريط القوائم (محرّك التحميل) + إضافة متصفح (Safari و Chrome)
تكتشف الفيديو في الصفحة وتسلّمه للتطبيق عشان ينزّله بالخلفية.

---

## ▶️ التشغيل السريع (بدون ما تفتح Xcode)

1. دبل-كلك على **`Build Purrload.command`**
   (أول مرة: كلك يمين ← Open لو طلع تحذير)
2. ينبني التطبيق تلقائياً ويتثبّت في **/Applications** ويشتغل.
3. في Safari: فعّل **تطوير ← السماح بالملحقات غير الموقّعة**، ثم فعّل Purrload من الإعدادات ← الملحقات.
   في Chrome: من نافذة التطبيق اضغط **"Set up the Chrome extension"**.

> يكفي أدوات المطوّر (Command Line Tools) — ما يحتاج تفتح Xcode إطلاقاً.

---

## 📂 محتويات المشروع (كل مجلد له دور — مو مكرر)

| المجلد / الملف | الدور |
|---|---|
| **`Purrload/`** | الكود المصدري + **محرّك التحميل** (DesktopApp بلغة Swift، يستخدم yt-dlp). هذا اللي **ينزّل الفيديو فعلياً**. |
| **`PurrloadXcode/`** | مشروع Xcode اللي **يبني تطبيق Mac + إضافة Safari** (جزء المتصفح اللي يكتشف الفيديو). |
| **`PurrloadSafari/`** | ملفات الإضافة (JavaScript/manifest) — **يقرأها PurrloadXcode** عند البناء. |
| **`Build Purrload.command`** | سكربت دبل-كلك يبني نسخة Release ويثبّتها تلقائياً. |
| **`Purrload-ChromeStore.zip`** | نسخة جاهزة لرفع إضافة Chrome على متجر Chrome الإلكتروني. |
| **`صور/`** | صور تعريفية بالمشروع. |

⚠️ الثلاث مجلدات (Purrload / PurrloadXcode / PurrloadSafari) **مترابطة وكلها ضرورية** — لا تحذف أو تعيد تسمية أي واحد منها.

---

## 🔗 كيف يشتغل (المعمارية)

```
المتصفح (PurrloadSafari)   ──►   تطبيق Mac (PurrloadXcode)   ──►   محرّك التحميل (Purrload/DesktopApp)
  يكتشف الفيديو                  يستضيف الإضافة في المتصفح           ينزّل عبر yt-dlp (localhost:47828)
```

- الإضافة تكتشف الفيديو في الصفحة وتعرض زر القطة 🐱
- عند الضغط ترسل الطلب للتطبيق عبر خادم محلي (HTTP + SSE للتقدّم اللحظي)
- المحرّك ينزّل بالخلفية مع تتبّع التقدّم/السرعة، إيقاف واستئناف، وسجل

---

## 🧰 التقنيات

Swift · SwiftUI · JavaScript · WebExtensions (Manifest V3) · HTTP/SSE · yt-dlp · ffmpeg · Xcode

## ✨ المميزات

- تحميل بضغطة واحدة (فيديو أو صوت)
- يكتشف YouTube و HLS و HTML5
- مدير تحميل: تقدّم، سرعة، إيقاف/استئناف، سجل
- تثبيت تلقائي للاعتماديات (yt-dlp + ffmpeg) — بدون Terminal
- واجهة عربية/إنجليزية (RTL)

## ⚠️ ملاحظات

- التطبيق موقّع محلياً (غير موقّع من Apple)، فـ Safari يحتاج تفعيل "Allow Unsigned Extensions" كل جلسة.
  للتوزيع النهائي بدون هذا: **Apple Developer ($99/سنة)** + Notarization.
- إضافة Chrome للتوزيع العام: ترفع على **Chrome Web Store** ($5 مرة واحدة).
- يشتغل على **macOS فقط** (المحرّك). إضافة المتصفح JS، لكن التحميل يحتاج المحرّك على الجهاز.

---

_Purrload — صُنع بحب 🐾 | الأيقونة مستوحاة من قطتي._
