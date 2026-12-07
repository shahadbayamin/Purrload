#!/bin/bash
# ───────────────────────────────────────────────────────────
#  Build Purrload.command
#  دبل-كلك يبني نسخة Release من إضافة Safari ويثبّتها ويشغّلها
#  بدون ما تفتحين Xcode. يحتاج فقط أدوات المطوّر (Command Line Tools).
# ───────────────────────────────────────────────────────────
cd "$(dirname "$0")"

PROJ="$(pwd)/PurrloadXcode/PurrloadClean/PurrloadClean.xcodeproj"
DD="/tmp/PurrloadRel"
APP="/Applications/Purrload.app"
LSR="/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister"

echo "🐱  بناء Purrload (نسخة Release)…"
echo

# تأكد من أدوات المطوّر
if ! xcode-select -p >/dev/null 2>&1; then
  echo "⚙️  لازم نثبّت أدوات المطوّر أول مرة…"
  xcode-select --install
  read -p "بعد ما يخلص التثبيت اضغط Enter للمتابعة…"
fi

# أوقف أي نسخة شغّالة
pkill -x PurrloadClean 2>/dev/null

# اكتشف اسم الـ scheme تلقائياً
SCHEME=$(xcodebuild -project "$PROJ" -list 2>/dev/null | awk '/Schemes:/{f=1;next} f&&NF{gsub(/^[ \t]+/,"");print;exit}')
[ -z "$SCHEME" ] && SCHEME="PurrloadClean"

# ابنِ Release
rm -rf "$DD"
if xcodebuild -project "$PROJ" -scheme "$SCHEME" -configuration Release \
     -derivedDataPath "$DD" -destination 'platform=macOS' \
     clean build CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY="-" >/tmp/purrload_build.log 2>&1; then
  echo "✅  البناء نجح"
else
  echo "❌  صار خطأ في البناء. آخر الأسطر:"
  tail -20 /tmp/purrload_build.log
  read -p "اضغط Enter للإغلاق…"; exit 1
fi

BUILT=$(find "$DD/Build/Products/Release" -maxdepth 1 -iname "*.app" | head -1)
if [ -z "$BUILT" ]; then
  echo "❌  ما لقيت التطبيق المبني."; read -p "اضغط Enter…"; exit 1
fi

# ثبّت في /Applications
rm -rf "$APP"
cp -R "$BUILT" "$APP"
xattr -cr "$APP" 2>/dev/null
codesign --force --deep --sign - "$APP" >/dev/null 2>&1

# سجّل الإضافة وشغّل
"$LSR" -f "$APP" >/dev/null 2>&1
APPEX=$(find "$APP/Contents/PlugIns" -maxdepth 1 -iname "*.appex" | head -1)
pluginkit -a "$APPEX" >/dev/null 2>&1
open "$APP"

echo
echo "🎉  تم! Purrload اتثبّت وتشغّل."
echo
echo "باقي خطوة وحدة في Safari (مرة كل تشغيل للجهاز):"
echo "   Safari ← الإعدادات ← متقدّم ← فعّلي «إظهار ميزات مطوّري الويب»"
echo "   ثم من القائمة فوق: تطوير ← السماح بالملحقات غير الموقّعة"
echo "   ثم: الإعدادات ← الملحقات ← حطّي صح على Purrload"
echo
read -p "اضغط Enter للإغلاق…"
