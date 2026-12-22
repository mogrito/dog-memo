#!/bin/zsh
set -e
cd "${0:A:h}"
APP=build/DogMemo.app
SET=build/AppIcon.iconset
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources $SET
cp Info.plist $APP/Contents/Info.plist
rm -f $APP/Contents/Resources/*.png
cp ../art/dog-*.png ../art/face-*.png $APP/Contents/Resources/
for n in 16 32 128 256 512; do
  sips -z $n $n ../art/icon.png --out $SET/icon_${n}x${n}.png >/dev/null
  sips -z $((n * 2)) $((n * 2)) ../art/icon.png --out $SET/icon_${n}x${n}@2x.png >/dev/null
done
iconutil -c icns $SET -o $APP/Contents/Resources/AppIcon.icns
swiftc -swift-version 5 -O -target arm64-apple-macosx14.0 Sources/*.swift -o $APP/Contents/MacOS/DogMemo
# SIGN_ID 에 Developer ID 인증서 이름을 넣으면 정식 서명, 없으면 이 맥 전용 서명
if [[ -n "$SIGN_ID" ]]; then
  codesign --force --options runtime --timestamp --sign "$SIGN_ID" $APP
else
  codesign --force --sign - $APP
fi
echo "빌드 완료: $PWD/$APP"
