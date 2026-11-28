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
 "Play/pause works by pressing the media key for you. Turn on MacRemoteHelper in System Settings → Privacy & Security → Accessibility.": "Oynat/duraklat, medya tuşuna senin yerine basarak çalışır. Sistem Ayarları → Gizlilik ve Güvenlik → Erişilebilirlik'te MacRemoteHelper'ı aç.",
 "Quit MacRemote": "MacRemote'tan Çık",
 "Remove": "Kaldır",
 "Tailscale – for remote use": "Tailscale – uzaktan kullanım",
 "Ready – waiting for your iPhone": "Hazır – iPhone bekleniyor",
 "Starting…": "Başlatılıyor…",
}

INFOPLIST_IOS = {
 "NSLocalNetworkUsageDescription": ("MacRemote finds and controls your Mac on the local network.", "MacRemote, yerel ağdaki Mac'ini bulup kontrol etmek için bunu kullanır."),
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
            key = re.sub(r'\\\([^)]*\)?\)?', '%@', m.group(1))
            if key.startswith("Pair with"):
                key = "Pair with %@"
            if key not in table and key not in skip:
                missing.append((folder, key))
print("missing:", missing)
