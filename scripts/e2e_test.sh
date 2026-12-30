#!/bin/bash
set +e
mkdir -p shots; cp manifesto.txt shots/ 2>/dev/null
adb wait-for-device
until [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = "1" ]; do sleep 3; done
sleep 40; adb shell input keyevent KEYCODE_HOME; sleep 3
adb shell settings put global hide_error_dialogs 1
adb shell 'echo "_ --disable-fre --no-default-browser-check --no-first-run" > /data/local/tmp/chrome-command-line'
adb shell am set-debug-app --persistent com.android.chrome
shot(){ adb exec-out screencap -p > shots/$1.png; adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml shots/$1.xml >/dev/null 2>&1; }
tapText(){ python3 - "$1" <<'P'
import re,sys,os
x=open('/tmp/ui.xml',encoding='utf-8',errors='ignore').read() if os.path.exists('/tmp/ui.xml') else ''
for t in sys.argv[1].split('|'):
  m=re.search(r'(?:text|content-desc)="[^"]*'+re.escape(t)+r'[^"]*"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]',x,re.I)
  if m:
    a,b,c,d=map(int,m.groups()); print((a+c)//2,(b+d)//2); break
P
}
dump(){ adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1; }
logcat_clear(){ adb logcat -c; }
logcat_clear
# 1) caminho real: link público no Chrome
adb shell am start -a android.intent.action.VIEW -d "https://afimguairasp-baixar.static.hf.space/?auto=1"; sleep 12
dump; P=$(tapText "Não|No thanks"); [ -n "$P" ] && adb shell input tap $P && sleep 2
shot b1_link_aberto; sleep 15; shot b2_download_iniciado
dump; P=$(tapText "Baixar|Download|Fazer o download"); [ -n "$P" ] && adb shell input tap $P && sleep 10 && shot b3_download_confirmado
adb shell ls -la /sdcard/Download/ > shots/downloads_chrome.txt 2>&1
adb shell am force-stop com.android.chrome
# 2) instalar o APK do canal (mesmo arquivo do manifesto)
adb install -r afim.apk > shots/install.txt 2>&1; cat shots/install.txt
adb shell dumpsys package br.com.afim.app | grep -E "versionCode|versionName|firstInstallTime" > shots/versao_instalada.txt
adb shell pm grant br.com.afim.app android.permission.ACCESS_FINE_LOCATION 2>/dev/null
adb shell pm grant br.com.afim.app android.permission.ACCESS_COARSE_LOCATION 2>/dev/null
adb shell pm grant br.com.afim.app android.permission.POST_NOTIFICATIONS 2>/dev/null
adb emu geo fix -48.3105 -20.3186 2>/dev/null
# 3) abrir e navegar
adb shell monkey -p br.com.afim.app -c android.intent.category.LAUNCHER 1; sleep 20; shot c1_abertura
sleep 15; shot c2_apos_ota
# fecha e reabre para aplicar OTA baixado em segundo plano
adb shell am force-stop br.com.afim.app; sleep 3; adb shell monkey -p br.com.afim.app -c android.intent.category.LAUNCHER 1; sleep 25; shot c3_reaberto
i=4
for t in "Começar|Entrar|Continuar" "E-mail|Email|Entrar com e-mail" "Criar conta|Cadastrar" "Termos|Privacidade"; do
  dump; P=$(tapText "$t"); if [ -n "$P" ]; then adb shell input tap $P; sleep 6; shot c${i}_toque; adb shell input keyevent KEYCODE_BACK; sleep 3; i=$((i+1)); fi
done
adb shell input swipe 540 1900 540 700; sleep 3; shot c9_rolagem
adb shell input keyevent KEYCODE_HOME; sleep 2; shot c10_home
adb logcat -d > shots/logcat.txt
adb logcat -d | grep -iE "FATAL EXCEPTION|ReactNativeJS.*(Error|Warning)|AndroidRuntime|ANR in|expo-updates|ExpoUpdates" > shots/erros_e_updates.txt
if grep -q "FATAL EXCEPTION\|ANR in br.com.afim" shots/logcat.txt; then R="CRASH/ANR"; else R="sem crash"; fi
echo "CANAL $CANAL | $R | $(cat shots/versao_instalada.txt | tr '\n' ' ')" | tee shots/resultado.txt
