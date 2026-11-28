import json, re, glob, sys, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

IOS = {
 "Add Mac": "Mac Ekle",
 "Add Mac manually": "Mac'i elle ekle",
 "Address": "Adres",
 "Battery": "Pil",
 "Brightness": "Parlaklık",
 "Brightness down": "Parlaklığı azalt",
 "Brightness up": "Parlaklığı artır",
 "Brightness works only on the built-in display.": "Parlaklık yalnızca dahili ekranda çalışır.",
 "CPU": "CPU",
 "Can't reach the Mac": "Mac'e ulaşılamıyor",
 "Cancel": "Vazgeç",
 "Charging": "Şarj oluyor",
 "Click the MacRemote icon in your Mac's menu bar and enter the 6-digit PIN shown there.": "Mac'inin menü çubuğundaki MacRemote simgesine tıkla ve orada görünen 6 haneli PIN'i gir.",
 "Connect": "Bağlan",
 "Connected remotely": "Uzaktan bağlı",
 "Connecting…": "Bağlanıyor…",
 "Display Off": "Ekranı Kapat",
 "Display turned off": "Ekran kapatıldı",
 "Forget": "Unut",
 "Forget this Mac": "Bu Mac'i unut",
 "It may be asleep, turned off or on another network. Retrying automatically.": "Uyuyor, kapalı ya da başka bir ağda olabilir. Otomatik olarak yeniden deneniyor.",
 "Lock": "Kilitle",
 "Looking for Macs on this Wi-Fi…": "Bu Wi-Fi'de Mac aranıyor…",
 "Mac Status": "Mac Durumu",
 "Mac is going to sleep": "Mac uyku moduna geçiyor",
 "Mac is restarting": "Mac yeniden başlatılıyor",
 "Mac is shutting down": "Mac kapatılıyor",
 "Mac locked": "Mac kilitlendi",
 "Macs": "Mac'ler",
 "Media": "Medya",
 "Memory": "Bellek",
 "Mute": "Sessize Al",
 "Muted": "Sessiz",
 "My Macs": "Mac'lerim",
 "Nearby": "Yakındakiler",
 "No volume control": "Ses kontrolü yok",
 "Not nearby": "Yakında değil",
 "On battery": "Pilde",
 "On battery · %@ left": "Pilde · %@ kaldı",
 "On this Wi-Fi": "Bu Wi-Fi'de",
 "Open MacRemoteHelper on your Mac and keep both devices on the same Wi-Fi. To control your Mac from anywhere, install Tailscale on both devices and pair once at home.": "Mac'inde MacRemoteHelper'ı aç ve iki cihazı aynı Wi-Fi'de tut. Mac'ini her yerden kontrol etmek için iki cihaza da Tailscale kur ve bir kere evde eşleştir.",
 "Pair with %@": "%@ ile eşleştir",
 "Pairing…": "Eşleştiriliyor…",
 "Play / Pause": "Oynat / Duraklat",
 "Play/pause needs the Accessibility permission on your Mac. Click the MacRemote icon in the menu bar and choose Open Settings.": "Oynat/duraklat için Mac'te Erişilebilirlik izni gerekiyor. Menü çubuğundaki MacRemote simgesine tıkla ve Ayarları Aç'ı seç.",
 "Please update the app on both devices.": "Lütfen uygulamayı iki cihazda da güncelle.",
 "Plugged in": "Prize takılı",
 "Port": "Port",
 "Power": "Güç",
 "Remote address": "Uzak adres",
 "Remote address…": "Uzak adres…",
 "Remote via Tailscale": "Tailscale ile uzaktan",
 "Restart": "Yeniden Başlat",
 "Restart the Mac?": "Mac yeniden başlatılsın mı?",
 "Retry": "Tekrar Dene",
 "Save": "Kaydet",
 "Shut Down": "Kapat",
 "Shut down the Mac?": "Mac kapatılsın mı?",
 "Sleep": "Uyut",
 "Tailscale name or IP": "Tailscale adı veya IP",
 "Tap to pair": "Eşleştirmek için dokun",
 "The Mac couldn't do that. Check the permission prompt on your Mac.": "Mac bunu yapamadı. Mac'teki izin penceresini kontrol et.",
 "Too many wrong tries. The Mac created a new PIN.": "Çok fazla hatalı deneme. Mac yeni bir PIN oluşturdu.",
 "Turn on Accessibility for MacRemoteHelper on your Mac to use play/pause.": "Oynat/duraklat için Mac'te MacRemoteHelper'a Erişilebilirlik iznini aç.",
 "Unmute": "Sesi Aç",
 "Unsaved work on the Mac may be lost.": "Mac'te kaydedilmemiş işler kaybolabilir.",
 "Uptime": "Açık kalma süresi",
 "Use your Mac's Tailscale name or 100.x.x.x address – the MacRemote menu on your Mac shows it. Tailscale must be running on both devices.": "Mac'inin Tailscale adını veya 100.x.x.x adresini yaz; Mac'teki MacRemote menüsünde görünür. Tailscale iki cihazda da açık olmalı.",
 "Used when the Mac isn't on the same Wi-Fi. Leave empty to use the Tailscale address the Mac reports automatically.": "Mac aynı Wi-Fi'de değilken kullanılır. Mac'in otomatik bildirdiği Tailscale adresini kullanmak için boş bırak.",
 "Volume down": "Sesi kıs",
 "Volume up": "Sesi aç",
 "Waiting for the Mac…": "Mac bekleniyor…",
 "Wrong PIN. Check the Mac's menu bar and try again.": "Yanlış PIN. Mac'in menü çubuğuna bakıp tekrar dene.",
 "1 finger: move · tap: click · double tap: double click": "1 parmak: imleç · dokun: tıkla · çift dokun: çift tıkla",
 "2 fingers, fast sideways: back / forward": "2 parmak, hızlı yana: geri / ileri",
 "2 fingers: scroll · tap: right click · pinch: zoom": "2 parmak: kaydır · dokun: sağ tık · sıkıştır: yakınlaştır",
 "3 fingers: up Mission Control · down App Exposé · sideways Spaces · tap: Look Up": "3 parmak: yukarı Mission Control · aşağı App Exposé · yana masaüstleri · dokun: Sözlükte Bak",
 "4 fingers: pinch Launchpad · spread Show Desktop": "4 parmak: sıkıştır Launchpad · aç Masaüstünü Göster",
 "Tap, then touch again and move: drag": "Dokun, sonra tekrar dokunup kaydır: sürükle",
 "Choose a Mac to control": "Kontrol edilecek Mac'i seç",
 "Close": "Kapat",
 "Connected": "Bağlı",
 "Connection": "Bağlantı",
 "Copy": "Kopyala",
 "Cut": "Kes",
 "Delete →": "Sağa Sil",
 "Face ID check failed. Turn Face ID unlock off and on again in the Mac tab.": "Face ID doğrulaması başarısız. Mac sekmesinde Face ID kilit açmayı yeniden aç.",
 "Face ID isn't set up on this iPhone.": "Bu iPhone'da Face ID kurulu değil.",
 "Face ID unlock is ready": "Face ID ile kilit açma hazır",
 "Fast": "Hızlı",
 "Find": "Bul",
 "Forget this Mac?": "Bu Mac unutulsun mu?",
 "Hide gestures": "Hareketleri gizle",
 "Show gestures": "Hareketleri göster",
 "Hide keyboard": "Klavyeyi gizle",
 "Show keyboard": "Klavyeyi göster",
 "Keyboard": "Klavye",
 "Trackpad": "Trackpad",
 "Remote": "Kumanda",
 "Mac": "Mac",
 "Left Click": "Sol Tık",
 "Right Click": "Sağ Tık",
 "Lock your Mac, then tap Unlock on the Remote tab. Face ID confirms it's you before the Mac types your password.": "Mac'ini kilitle, sonra Kumanda sekmesinde Kilidi Aç'a dokun. Mac parolanı yazmadan önce Face ID senin olduğunu doğrular.",
 "Mac is locked": "Mac kilitli",
 "Mac unlocked": "Mac'in kilidi açıldı",
 "Mouse, keyboard and play/pause need the Accessibility permission on your Mac (System Settings → Privacy & Security → Accessibility → MacRemoteHelper).": "Fare, klavye ve oynat/duraklat için Mac'te Erişilebilirlik izni gerekiyor (Sistem Ayarları → Gizlilik ve Güvenlik → Erişilebilirlik → MacRemoteHelper).",
 "Natural scrolling": "Doğal kaydırma",
 "New Tab": "Yeni Sekme",
 "Next": "Sonraki",
 "Previous": "Önceki",
 "Next Tab": "Sonraki Sekme",
 "Prev. Tab": "Önceki Sekme",
 "Normal": "Normal",
 "Slow": "Yavaş",
 "Very fast": "Çok hızlı",
 "Not connected": "Bağlı değil",
 "On your Mac, open MacRemoteHelper and save your login password under \"Unlock with Face ID\".": "Mac'inde MacRemoteHelper'ı aç ve \"Face ID ile Kilit Aç\" bölümüne giriş parolanı kaydet.",
 "Then turn it on here.": "Sonra buradan aç.",
 "Password saved on the Mac.": "Parola Mac'e kaydedildi.",
 "Paste": "Yapıştır",
 "Pointer speed": "İmleç hızı",
 "Quit App": "Uygulamadan Çık",
 "Ready": "Hazır",
 "Redo": "Yinele",
 "Undo": "Geri Al",
 "Save your password in MacRemoteHelper on the Mac first.": "Önce Mac'teki MacRemoteHelper'a parolanı kaydet.",
 "Select All": "Tümünü Seç",
 "Shortcuts": "Kısayollar",
 "Spotlight": "Spotlight",
 "Status": "Durum",
 "Switch App": "Uygulama Değiştir",
 "Switch Mac": "Mac Değiştir",
 "Tap here and type: every key goes straight to your Mac. Dictation works too.": "Buraya dokun ve yaz: her tuş doğrudan Mac'ine gider. Dikte de çalışır.",
 "The Mac didn't unlock. Is the saved password still correct?": "Mac'in kilidi açılmadı. Kayıtlı parola hâlâ doğru mu?",
 "The Mac isn't locked.": "Mac kilitli değil.",
 "This iPhone doesn't support Face ID unlock.": "Bu iPhone Face ID ile kilit açmayı desteklemiyor.",
 "Turn On Face ID Unlock": "Face ID ile Kilit Açmayı Aç",
 "Turn on Accessibility for MacRemoteHelper on your Mac (needed for mouse, keyboard and play/pause).": "Mac'inde MacRemoteHelper için Erişilebilirlik iznini aç (fare, klavye ve oynat/duraklat için gerekli).",
 "Turn on Face ID unlock in the Mac tab first.": "Önce Mac sekmesinden Face ID ile kilit açmayı aç.",
 "Typing to Mac": "Mac'e yazılıyor",
 "Unlock": "Kilidi Aç",
 "Unlock Now": "Şimdi Aç",
 "Unlock %@": "%@ kilidini aç",
 "Unlock with Face ID": "Face ID ile Kilit Aç",
 "Unlocking…": "Kilit açılıyor…",
 "Volume": "Ses",
 "You'll need the PIN to pair again.": "Tekrar eşleştirmek için PIN gerekecek.",
 "Mission Control": "Mission Control",
 "App Exposé": "App Exposé",
 "Previous Space": "Önceki Masaüstü",
 "Next Space": "Sonraki Masaüstü",
 "Show Desktop": "Masaüstünü Göster",
 "Launchpad": "Launchpad",
 "Back": "Geri",
 "Forward": "İleri",
 "Zoom In": "Yakınlaştır",
 "Zoom Out": "Uzaklaştır",
 "Look Up": "Sözlükte Bak",
 "Clear": "Sil",
 "Every key goes straight to your Mac. Dictation works too.": "Her tuş doğrudan Mac'ine gider. Dikte de çalışır.",
 "Live": "Canlı",
 "Modifiers": "Değiştirici Tuşlar",
 "Multi-touch": "Çoklu dokunma",
 "Offline – tap to retry": "Çevrimdışı – yeniden dene",
 "Re-pair key": "Anahtarı yenile",
 "Settings": "Ayarlar",
 "Tailscale": "Tailscale",
 "Tap to type": "Yazmak için dokun",
 "Transport": "Çalma",
 "Wi-Fi": "Wi-Fi",
 "Remote link": "Uzak bağlantı",
 "Online": "Çevrimiçi",
 "Link": "Bağlantı",
}

MAC = {
 "Accessibility permission needed": "Erişilebilirlik izni gerekli",
 "Addresses": "Adresler",
 "Check Again": "Tekrar Kontrol Et",
 "Connected": "Bağlı",
 "Enter this PIN on your iPhone. A new PIN is created after each pairing.": "Bu PIN'i iPhone'una gir. Her eşleştirmeden sonra yeni PIN oluşur.",
 "New PIN": "Yeni PIN",
 "No network connection": "Ağ bağlantısı yok",
 "None yet": "Henüz yok",
 "Open Settings": "Ayarları Aç",
 "Open at login": "Girişte aç",
 "Paired devices": "Eşleşmiş cihazlar",
 "Pairing PIN": "Eşleştirme PIN'i",
 "Quit MacRemote": "MacRemote'tan Çık",
 "Remove": "Kaldır",
 "Tailscale – for remote use": "Tailscale – uzaktan kullanım",
 "Ready – waiting for your iPhone": "Hazır – iPhone bekleniyor",
 "Starting…": "Başlatılıyor…",
 "Enter your Mac login password once. It stays in this Mac's Keychain and is typed into the lock screen only after Face ID succeeds on your iPhone.": "Mac giriş parolanı bir kez gir. Bu Mac'in Anahtar Zinciri'nde kalır ve yalnızca iPhone'unda Face ID başarılı olunca kilit ekranına yazılır.",
 "Keychain error %lld.": "Anahtar Zinciri hatası %lld.",
 "Mac password": "Mac parolası",
 "On your iPhone, open the Mac tab and turn on Face ID unlock.": "iPhone'unda Mac sekmesini aç ve Face ID ile kilit açmayı etkinleştir.",
 "Password saved": "Parola kaydedildi",
 "Save": "Kaydet",
 "That isn't your Mac login password.": "Bu, Mac giriş parolan değil.",
 "The trackpad, keyboard and play/pause need this. Turn on MacRemoteHelper in System Settings → Privacy & Security → Accessibility.": "Trackpad, klavye ve oynat/duraklat için gerekli. Sistem Ayarları → Gizlilik ve Güvenlik → Erişilebilirlik'te MacRemoteHelper'ı aç.",
 "Unlock with Face ID": "Face ID ile Kilit Aç",
 "Reset Permission": "İzni Sıfırla",
 "Already switched on but still shown here? Click Reset Permission, then switch MacRemoteHelper on again in the list.": "Açık olduğu hâlde burada görünüyor mu? İzni Sıfırla'ya tıkla, sonra listede MacRemoteHelper'ı yeniden aç.",
 "Last attempt: %@": "Son deneme: %@",
 "Mac wasn't locked – nothing typed": "Mac kilitli değildi – hiçbir şey yazılmadı",
 "No saved password (or Keychain refused access)": "Kayıtlı parola yok (ya da Anahtar Zinciri erişime izin vermedi)",
 "Typed the password but the Mac stayed locked": "Parola yazıldı ama Mac kilitli kaldı",
 "Typed the password but the Mac stayed locked (%lld characters not on the current keyboard layout)": "Parola yazıldı ama Mac kilitli kaldı (%lld karakter mevcut klavye düzeninde yok)",
 "Unlocked": "Kilit açıldı",
 "Waking the display…": "Ekran uyandırılıyor…",
}

INFOPLIST_IOS = {
 "NSLocalNetworkUsageDescription": ("MacRemote finds and controls your Mac on the local network.", "MacRemote, yerel ağdaki Mac'ini bulup kontrol etmek için bunu kullanır."),
 "NSFaceIDUsageDescription": ("MacRemote uses Face ID to confirm it's you before unlocking your Mac.", "MacRemote, Mac'inin kilidini açmadan önce senin olduğunu doğrulamak için Face ID kullanır."),
}
INFOPLIST_MAC = {
 "NSAppleEventsUsageDescription": ("MacRemote needs this to restart or shut down your Mac when you ask from your iPhone.", "MacRemote, iPhone'dan istediğinde Mac'ini yeniden başlatmak veya kapatmak için buna ihtiyaç duyar."),
 "NSLocalNetworkUsageDescription": ("MacRemote lets your iPhone find this Mac on the local network.", "MacRemote, iPhone'unun bu Mac'i yerel ağda bulmasını sağlar."),
}

def catalog(d):
    strings = {}
    for k in sorted(d):
        strings[k] = {"localizations": {"tr": {"stringUnit": {"state": "translated", "value": d[k]}}}}
    return {"sourceLanguage": "en", "strings": strings, "version": "1.0"}

def plist_catalog(d):
    strings = {}
    for k in sorted(d):
        en, tr = d[k]
        strings[k] = {"comment": "Privacy - usage description", "extractionState": "manual", "localizations": {
            "en": {"stringUnit": {"state": "translated", "value": en}},
            "tr": {"stringUnit": {"state": "translated", "value": tr}}}}
    return {"sourceLanguage": "en", "strings": strings, "version": "1.0"}

def write(path, obj):
    with open(os.path.join(ROOT, path), "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, indent=2)
        f.write("\n")

write("iOS/Localizable.xcstrings", catalog(IOS))
write("Mac/Localizable.xcstrings", catalog(MAC))
write("iOS/InfoPlist.xcstrings", plist_catalog(INFOPLIST_IOS))
write("Mac/InfoPlist.xcstrings", plist_catalog(INFOPLIST_MAC))

# Check: every literal used in localizable APIs has a translation.
pat = re.compile(r'(?:Text|Label|Button|Toggle|Section|TextField|navigationTitle|Card|alert|accessibilityLabel\(Text|help\(Text|LocalizedStringKey|String\(localized:|title:|label:)\s*\(?\s*"((?:[^"\\]|\\.)*)"')
skip = {"CPU", "Port"}
missing = []
for folder, table in (("iOS", IOS), ("Mac", MAC)):
    for f in glob.glob(os.path.join(ROOT, folder, "**/*.swift"), recursive=True):
        for m in pat.finditer(open(f, encoding="utf-8").read()):
            key = re.sub(r'\\\((?:[^()]|\([^()]*\))*\)', '%@', m.group(1)).replace('\\"', '"')
            if key.startswith("Pair with"):
                key = "Pair with %@"
            if key.startswith("Unlock \\("):
                key = "Unlock %@"
            if key not in table and key not in skip:
                missing.append((folder, key))
print("missing:", missing)
