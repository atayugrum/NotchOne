// English, Turkish, German and Spanish. The choice is remembered; the first visit follows the browser's language.
(() => {
  const strings = {
    en: {
      "meta.title": "NotchOne", "meta.description": "NotchOne turns the MacBook notch into a home for what's playing, the weather, files, translation and system stats. Free, with no accounts or tracking.",
      "nav.home": "Home", "nav.features": "Features", "nav.privacy": "Privacy", "nav.support": "Feedback", "nav.download": "Download", "privacy.href": "privacy.html", "nav.terms": "Terms", "terms.href": "terms.html",
      "hero.tag": "Free for your MacBook", "hero.title": "Your notch,<br>doing something useful.",
      "hero.lead": "NotchOne shows what's playing, the weather, your devices, files and running jobs right in the MacBook notch. Free, with no accounts and no tracking.",
      "hero.cta": "Download for macOS", "hero.more": "See what it does", "hero.note": "Beta 5, 14.6 MB. macOS 14 or later. Signed and notarized.",
      "demo.menu1": "File", "demo.menu2": "Edit", "demo.menu3": "View", "demo.on": "On", "demo.cloudy": "Cloudy", "demo.battery": "Battery",
      "demo.hint": "Try it:", "demo.music": "Music", "demo.volume": "Volume", "demo.focus": "Focus", "demo.note": "Notification", "demo.noteTitle": "Ada: Lunch?", "demo.noteBody": "See you at one.", "demo.charge": "Charging", "demo.open": "Open",
      "demo.home": "Home", "demo.weather": "Weather", "demo.system": "System", "demo.translate": "Translate", "demo.notes": "Notes",
      "demo.label": "A working notch demo", "demo.try": "Try the notch",
      "marquee": "Now Playing,Weather,Shelf,AirDrop,Translate,Clipboard,Search,System,Device batteries,Notes,Notifications,Focus,Volume,Brightness,Mirror",
      "ch.label": "Features", "shape.notch": "Notch", "shape.pill": "Pill",
      "ch.home.name": "Home", "ch.home.title": "Everything at a glance", "ch.home.text": "With nothing playing, Home shows the time, the forecast and big buttons for what you use most. When music starts, it comes up front.",
      "ch.nowplaying.name": "Now Playing", "ch.nowplaying.title": "Your music, up top", "ch.nowplaying.text": "Music, Spotify and browsers, with controls and the album colour. The bars beside the closed notch move with the sound.",
      "ch.weather.name": "Weather", "ch.weather.title": "The forecast in the notch", "ch.weather.text": "Now, today and the days ahead, in your language and your units.",
      "ch.system.name": "System", "ch.system.title": "Your Mac and its devices", "ch.system.text": "CPU, memory and network with a minute of history, plus the battery of your AirPods, keyboard and mouse.",
      "ch.displays.name": "Displays", "ch.displays.title": "Your monitors, from the notch", "ch.displays.text": "Brightness and volume of your external monitors, their inputs, and one click to hand the screen to a console or PC and back. Off until you turn it on.",
      "ch.translate.name": "Translate", "ch.translate.title": "Translate anything", "ch.translate.text": "⌃⌥T translates the selection in any app, on-device with Apple's models.",
      "ch.drop.name": "Drop", "ch.drop.title": "Drop files on the notch", "ch.drop.text": "Keep them on the Shelf, AirDrop them, or convert and compress images and PDFs.",
      "ch.notes.name": "Notes", "ch.notes.title": "A scratchpad that's always there", "ch.notes.text": "It saves as you type and stays on your Mac.",
      "ch.alert.name": "Alerts", "ch.alert.title": "Read it without leaving", "ch.alert.text": "A notification opens under the notch, with the app, the sender and the message. Click it to go to the app.",
      "ch.notifications.name": "Notifications", "ch.notifications.title": "Never miss a notification", "ch.notifications.text": "They open under the notch and stay in their own tab, so you can read them later.",
      "ch.pasha.name": "Pasha", "ch.pasha.title": "A golden retriever in your notch", "ch.pasha.text": "His own tab is a garden: feed him, throw him a toy, ask for a trick. He can also live out on your screen.",
      "ch.compact.name": "Compact", "ch.compact.title": "Just one row", "ch.compact.text": "Compact mode keeps the notch small when you want less on screen.",
      "ch.settings.name": "Settings", "ch.settings.title": "Settings, right there", "ch.settings.text": "Everything is set up inside the notch, so you never leave what you're doing.",
      "ch.tour.name": "Tour", "ch.tour.title": "A short tour to start", "ch.tour.text": "The first launch shows you around, and each permission waits for your click.",
      "nav.pasha": "Pasha", "pasha.tag": "The house dog", "pasha.title": "Meet Pasha.",
      "pasha.lead": "A golden retriever who lives in your notch. He floats down on a balloon to wander your screen, naps when you step away, and tells you when a meeting's about to start. Optional, and as quiet as you like.",
      "pasha.gardenSrc": "images/pasha/garden-en.webp", "pasha.gardenAlt": "Pasha's garden in the open notch: his house, toy box, bed and bowls",
      "pasha.gardenCaption": "His own tab: a garden with his house, bed, bowls and toy box. Day, night, rain and snow follow your weather.",
      "pasha.shotNotch": "Beside the notch, dancing to your music.", "pasha.shotNotchSrc": "images/pasha/real-notch-en.webp",
      "pasha.shotBalloon": "Down from the notch on a balloon.", "pasha.shotBalloonSrc": "images/pasha/real-balloon-en.webp",
      "pasha.shotSpeak": "A word when a meeting's about to start.", "pasha.shotSpeakSrc": "images/pasha/real-speak-en.webp",
      "pasha.shotButterfly": "Chasing butterflies while you work.", "pasha.shotButterflySrc": "images/pasha/real-butterfly-en.webp",
      "pasha.home": "In the notch or on your screen", "pasha.homeText": "He sits beside the notch or roams the bottom of your screen, and floats between the two on a balloon. Now and then he pops in for a nap by himself.",
      "pasha.play": "Throw him a toy", "pasha.playText": "A ball, a frisbee, his rubber duck: wherever it lands, he runs after it and brings it back.",
      "pasha.help": "Helpful, not needy", "pasha.helpBubble": "Your meeting starts soon", "pasha.helpText": "He carries new screenshots and downloads to the Shelf, reminds you of meetings, suggests a break after an hour, and only asks for food or a game now and then.",
      "pasha.weather": "Dressed for the weather", "pasha.weatherText": "A raincoat in the rain, a beanie in the cold, sunglasses in the sun.",
      "pasha.tricks": "Tricks", "pasha.tricksText": "Shake paw, roll over, spin, beg, lie down, speak.",
      "pasha.pet": "Pick him up, pet him", "pasha.petText": "Drag him anywhere and let go, rub the pointer over him to pet him, or drop files on him for the Shelf. Turn him on in Settings → Appearance.",
      "more.title": "And it doesn't stop there.", "more.search": "Search", "more.searchText": "Looks through your clipboard, shelf and tabs.", "search.demo": "invoice.pdf",
      "more.noteBubble": "New message", "more.note": "Notifications", "more.noteText": "Every notification shows in the notch, and you can read it later in its own tab.",
      "more.battery": "Device batteries", "more.batteryText": "AirPods, keyboard and mouse, and a warning when one runs low.",
      "more.perm": "You decide", "more.permText": "Nothing asks for permission on launch. Each one waits for your click in the tour.",
      "more.colour": "The album's colour", "more.colourText": "The notch takes on the colour of what you're listening to.",
      "end.title": "Make your notch work.", "end.text": "No accounts and no analytics in the app. The weather gets your area rounded to about 1 km; everything else stays on your Mac.", "end.weather": "Weather data by", "end.github": "View on GitHub", "end.support": "Support NotchOne", "feedback.support": "Free to use. A coffee helps keep it going.", "end.brands": "Apple, Mac, MacBook, AirPods and Spotify are trademarks of their owners. NotchOne isn't affiliated with them.",
      "feedback.title": "NotchOne Feedback", "feedback.heading": "Tell me what you think.", "feedback.lead": "Found a bug, missing a feature, or just want to say hi? Your message comes straight to me.",
      "feedback.kind": "What's it about?", "feedback.bug": "Bug", "feedback.idea": "Idea", "feedback.question": "Question", "feedback.other": "Other", "feedback.message": "Your message",
      "feedback.empty": "Write a message first.", "feedback.send": "Open in my mail app", "feedback.note": "This opens your mail app with the message ready. Nothing is sent until you press send there.",
      "feedback.direct": "Or reach me directly", "feedback.mail": "Email", "feedback.copy": "Copy", "feedback.copied": "Copied", "feedback.linkedin": "Connect with me",
      "nav.changelog": "Changes", "changelog.title": "NotchOne Changes", "changelog.heading": "What's new", "changelog.lead": "Every beta, newest first. NotchOne updates itself; this is what each update brought.",
    },
    tr: {
      "meta.title": "NotchOne", "meta.description": "NotchOne, MacBook notch'unu çalan müziğin, hava durumunun, dosyaların, çevirinin ve sistem bilgilerinin evine dönüştürür. Ücretsiz, hesap ve takip yok.",
      "nav.home": "Ana Sayfa", "nav.features": "Özellikler", "nav.privacy": "Gizlilik", "nav.support": "Geri Bildirim", "nav.download": "İndir", "privacy.href": "privacy-tr.html", "nav.terms": "Kullanım Şartları", "terms.href": "terms-tr.html",
      "hero.tag": "MacBook'un için ücretsiz", "hero.title": "Notch'un artık<br>işe yarıyor.",
      "hero.lead": "NotchOne çalan müziği, hava durumunu, cihazlarını, dosyalarını ve devam eden işlerini MacBook notch'unda gösterir. Ücretsiz, hesap yok, takip yok.",
      "hero.cta": "macOS için indir", "hero.more": "Neler yapıyor?", "hero.note": "Beta 5, 14,6 MB. macOS 14 veya üstü. İmzalı ve onaylı.",
      "demo.menu1": "Dosya", "demo.menu2": "Düzen", "demo.menu3": "Görünüm", "demo.on": "Açık", "demo.cloudy": "Bulutlu", "demo.battery": "Pil",
      "demo.hint": "Dene:", "demo.music": "Müzik", "demo.volume": "Ses", "demo.focus": "Odak", "demo.note": "Bildirim", "demo.noteTitle": "Ada: Öğle yemeği?", "demo.noteBody": "Birde görüşürüz.", "demo.charge": "Şarj", "demo.open": "Aç",
      "demo.home": "Ana Sayfa", "demo.weather": "Hava", "demo.system": "Sistem", "demo.translate": "Çeviri", "demo.notes": "Notlar",
      "demo.label": "Çalışan bir notch demosu", "demo.try": "Notch'u dene",
      "marquee": "Şimdi Çalıyor,Hava Durumu,Raf,AirDrop,Çeviri,Pano,Arama,Sistem,Cihaz pilleri,Notlar,Bildirimler,Odak,Ses,Parlaklık,Ayna",
      "ch.label": "Özellikler", "shape.notch": "Notch", "shape.pill": "Hap",
      "ch.home.name": "Ana Sayfa", "ch.home.title": "Her şey tek bakışta", "ch.home.text": "Bir şey çalmıyorken Ana Sayfa saati, hava tahminini ve en çok kullandıkların için büyük düğmeleri gösterir. Müzik başlayınca o öne geçer.",
      "ch.nowplaying.name": "Şimdi Çalıyor", "ch.nowplaying.title": "Müziğin hep üstte", "ch.nowplaying.text": "Music, Spotify ve tarayıcılar; kontroller ve albüm rengiyle. Kapalı notch'un yanındaki çubuklar sesle birlikte oynar.",
      "ch.weather.name": "Hava", "ch.weather.title": "Hava durumu notch'ta", "ch.weather.text": "Şimdi, bugün ve önümüzdeki günler; senin dilinde ve senin birimlerinde.",
      "ch.system.name": "Sistem", "ch.system.title": "Mac'in ve cihazların", "ch.system.text": "Bir dakikalık geçmişle CPU, bellek ve ağ; ayrıca AirPods, klavye ve farenin pili.",
      "ch.displays.name": "Ekranlar", "ch.displays.title": "Monitörlerin notch'ta", "ch.displays.text": "Harici monitörlerinin parlaklığı, sesi ve girişleri; ekranı tek tıkla bir konsola ya da PC'ye verip geri al. Sen açana kadar kapalıdır.",
      "ch.translate.name": "Çeviri", "ch.translate.title": "Her şeyi çevir", "ch.translate.text": "⌃⌥T, herhangi bir uygulamadaki seçili metni Apple'ın cihaz içi modelleriyle çevirir.",
      "ch.drop.name": "Bırak", "ch.drop.title": "Dosyaları notch'a bırak", "ch.drop.text": "Rafta tut, AirDrop ile gönder ya da görselleri ve PDF'leri dönüştür ve sıkıştır.",
      "ch.notes.name": "Notlar", "ch.notes.title": "Hep elinin altında bir not defteri", "ch.notes.text": "Yazarken kaydeder ve Mac'inde kalır.",
      "ch.alert.name": "Uyarılar", "ch.alert.title": "İşini bırakmadan oku", "ch.alert.text": "Bildirim notch'un altında açılır; uygulama, gönderen ve mesaj görünür. Tıklayınca uygulamaya geçersin.",
      "ch.notifications.name": "Bildirimler", "ch.notifications.title": "Hiçbir bildirimi kaçırma", "ch.notifications.text": "Notch'un altında açılır ve kendi sekmesinde durur, sonra okuyabilirsin.",
      "ch.pasha.name": "Pasha", "ch.pasha.title": "Notch'unda bir golden retriever", "ch.pasha.text": "Kendi sekmesi bir bahçe: mamasını ver, oyuncak at, numara iste. İstersen ekranında da gezer.",
      "ch.compact.name": "Kompakt", "ch.compact.title": "Tek satır yeter", "ch.compact.text": "Ekranda daha az şey istediğinde kompakt mod notch'u küçük tutar.",
      "ch.settings.name": "Ayarlar", "ch.settings.title": "Ayarlar da burada", "ch.settings.text": "Her şey notch'un içinden ayarlanır, yaptığın işi bırakmana gerek kalmaz.",
      "ch.tour.name": "Tur", "ch.tour.title": "Başlangıçta kısa bir tur", "ch.tour.text": "İlk açılışta her şeyi gösterir, her izin de senin tıklamanı bekler.",
      "nav.pasha": "Pasha", "pasha.tag": "Evin köpeği", "pasha.title": "Pasha'yla tanış.",
      "pasha.lead": "Notch'unda yaşayan bir golden retriever. Ekranında gezmek için balonla süzülüp iner, sen uzaklaşınca uyuklar, toplantın başlamak üzereyken haber verir. İsteğe bağlı ve istediğin kadar sessiz.",
      "pasha.gardenSrc": "images/pasha/garden-tr.webp", "pasha.gardenAlt": "Açık notch'ta Pasha'nın bahçesi: kulübesi, oyuncak kutusu, yatağı ve kapları",
      "pasha.gardenCaption": "Kendi sekmesi: kulübesi, yatağı, kapları ve oyuncak kutusuyla bir bahçe. Gündüz, gece, yağmur ve kar senin havana göre.",
      "pasha.shotNotch": "Notch'un yanında, müziğinle dans ederken.", "pasha.shotNotchSrc": "images/pasha/real-notch-tr.webp",
      "pasha.shotBalloon": "Notch'tan balonla iniyor.", "pasha.shotBalloonSrc": "images/pasha/real-balloon-tr.webp",
      "pasha.shotSpeak": "Toplantın başlamak üzereyken haber veriyor.", "pasha.shotSpeakSrc": "images/pasha/real-speak-tr.webp",
      "pasha.shotButterfly": "Sen çalışırken kelebek kovalıyor.", "pasha.shotButterflySrc": "images/pasha/real-butterfly-tr.webp",
      "pasha.home": "Notch'ta ya da ekranında", "pasha.homeText": "Notch'un yanında oturur ya da ekranının altında gezer; ikisi arasında balonla süzülür. Ara sıra kendi kendine notch'a girip şekerleme yapar.",
      "pasha.play": "Ona oyuncak at", "pasha.playText": "Top, frizbi, lastik ördeği: nereye düşerse düşsün koşup geri getirir.",
      "pasha.help": "Yardımsever, yapışkan değil", "pasha.helpBubble": "Toplantın başlamak üzere", "pasha.helpText": "Yeni ekran görüntülerini ve indirmeleri Rafa taşır, toplantıları hatırlatır, bir saatin sonunda mola önerir; mama ya da oyun ancak ara sıra ister.",
      "pasha.weather": "Havaya göre giyinir", "pasha.weatherText": "Yağmurda yağmurluk, soğukta bere, güneşte gözlük.",
      "pasha.tricks": "Numaralar", "pasha.tricksText": "Pati ver, yuvarlan, dön, yalvar, yat, havla.",
      "pasha.pet": "Kucağına al, sev", "pasha.petText": "İstediğin yere sürükleyip bırak, üstünde fareyi gezdirerek sev ya da Rafa koyması için üstüne dosya bırak. Ayarlar → Görünüm'den aç.",
      "more.title": "Bununla da bitmiyor.", "more.search": "Arama", "more.searchText": "Panonda, rafında ve sekmelerinde arar.", "search.demo": "fatura.pdf",
      "more.noteBubble": "Yeni mesaj", "more.note": "Bildirimler", "more.noteText": "Her bildirim notch'ta görünür, sonra kendi sekmesinden okuyabilirsin.",
      "more.battery": "Cihaz pilleri", "more.batteryText": "AirPods, klavye ve fare; pil azaldığında da uyarı.",
      "more.perm": "Karar senin", "more.permText": "Açılışta hiçbir izin sorulmaz. Her biri turda senin tıklamanı bekler.",
      "more.colour": "Albümün rengi", "more.colourText": "Notch, dinlediğin şarkının rengini alır.",
      "end.title": "Notch'unu çalıştır.", "end.text": "Uygulamada hesap ve analitik yok. Hava durumu servisi bölgeni yaklaşık 1 km'ye yuvarlanmış görür; geri kalan her şey Mac'inde kalır.", "end.weather": "Hava durumu verisi:", "end.github": "GitHub'da gör", "end.support": "NotchOne'ı destekle", "feedback.support": "Ücretsiz kullanılır. Bir kahve geliştirmeye destek olur.", "end.brands": "Apple, Mac, MacBook, AirPods ve Spotify sahiplerinin markalarıdır. NotchOne'ın onlarla bir bağlantısı yoktur.",
      "feedback.title": "NotchOne Geri Bildirim", "feedback.heading": "Ne düşündüğünü söyle.", "feedback.lead": "Bir hata mı buldun, bir özellik mi eksik, yoksa sadece selam mı vermek istiyorsun? Mesajın doğrudan bana gelir.",
      "feedback.kind": "Konu ne?", "feedback.bug": "Hata", "feedback.idea": "Fikir", "feedback.question": "Soru", "feedback.other": "Diğer", "feedback.message": "Mesajın",
      "feedback.empty": "Önce bir mesaj yaz.", "feedback.send": "Mail uygulamamda aç", "feedback.note": "Mail uygulaman mesaj hazır şekilde açılır. Oradan göndermeden hiçbir şey gitmez.",
      "feedback.direct": "Ya da doğrudan ulaş", "feedback.mail": "E-posta", "feedback.copy": "Kopyala", "feedback.copied": "Kopyalandı", "feedback.linkedin": "Benimle bağlantı kur",
      "nav.changelog": "Değişiklikler", "changelog.title": "NotchOne Değişiklikler", "changelog.heading": "Neler yeni", "changelog.lead": "Her beta, en yenisi en üstte. NotchOne kendini günceller; her güncellemenin getirdikleri burada.",
    },
    de: {
      "meta.title": "NotchOne", "meta.description": "NotchOne macht die Notch deines MacBook zum Zuhause für Musik, Wetter, Dateien, Übersetzung und Systemwerte. Kostenlos, ohne Accounts und ohne Tracking.", "nav.home": "Start",
      "nav.features": "Funktionen", "nav.privacy": "Datenschutz", "nav.support": "Feedback",
      "nav.download": "Download", "privacy.href": "privacy.html", "nav.terms": "Nutzungsbedingungen",
      "terms.href": "terms.html", "hero.tag": "Kostenlos für dein MacBook", "hero.title": "Deine Notch,<br>endlich nützlich.",
      "hero.lead": "NotchOne zeigt, was läuft, das Wetter, deine Geräte, Dateien und laufende Aufgaben direkt in der Notch deines MacBook. Kostenlos, ohne Accounts und ohne Tracking.", "hero.cta": "Für macOS laden", "hero.more": "Sieh, was es kann",
      "hero.note": "Beta 5, 14,6 MB. macOS 14 oder neuer. Signiert und notarisiert.", "demo.menu1": "Ablage", "demo.menu2": "Bearbeiten",
      "demo.menu3": "Darstellung", "demo.on": "An", "demo.cloudy": "Bewölkt",
      "demo.battery": "Batterie", "demo.hint": "Probier’s aus:", "demo.music": "Musik",
      "demo.volume": "Lautstärke", "demo.focus": "Fokus", "demo.note": "Mitteilung",
      "demo.noteTitle": "Ada: Mittagessen?", "demo.noteBody": "Bis um eins.", "demo.charge": "Lädt",
      "demo.open": "Öffnen", "demo.home": "Start", "demo.weather": "Wetter",
      "demo.system": "System", "demo.translate": "Übersetzen", "demo.notes": "Notizen",
      "demo.label": "Eine funktionierende Notch-Demo", "demo.try": "Probier die Notch aus", "marquee": "Jetzt läuft,Wetter,Ablage,AirDrop,Übersetzen,Zwischenablage,Suche,System,Gerätebatterien,Notizen,Mitteilungen,Fokus,Lautstärke,Helligkeit,Spiegel",
      "ch.label": "Funktionen", "shape.notch": "Notch", "shape.pill": "Pille",
      "ch.home.name": "Start", "ch.home.title": "Alles auf einen Blick", "ch.home.text": "Wenn nichts läuft, zeigt „Start“ die Uhrzeit, die Vorhersage und große Tasten für das, was du am meisten nutzt. Sobald Musik läuft, rückt sie nach vorn.",
      "ch.nowplaying.name": "Jetzt läuft", "ch.nowplaying.title": "Deine Musik, ganz oben", "ch.nowplaying.text": "Musik, Spotify und Browser, mit Steuerung und der Albumfarbe. Die Balken neben der geschlossenen Notch bewegen sich mit dem Ton.",
      "ch.weather.name": "Wetter", "ch.weather.title": "Die Vorhersage in der Notch", "ch.weather.text": "Jetzt, heute und die nächsten Tage, in deiner Sprache und deinen Einheiten.",
      "ch.system.name": "System", "ch.system.title": "Dein Mac und seine Geräte", "ch.system.text": "CPU, Speicher und Netzwerk mit einer Minute Verlauf, dazu die Batterie deiner AirPods, Tastatur und Maus.",
      "ch.displays.name": "Displays", "ch.displays.title": "Deine Monitore, über die Notch", "ch.displays.text": "Helligkeit und Lautstärke deiner externen Monitore, ihre Eingänge und ein Klick, um den Bildschirm an eine Konsole oder einen PC zu geben und zurück. Aus, bis du es einschaltest.",
      "ch.translate.name": "Übersetzen", "ch.translate.title": "Übersetze alles", "ch.translate.text": "⌃⌥T übersetzt die Auswahl in jeder App, auf dem Gerät mit Apples Modellen.",
      "ch.drop.name": "Ablegen", "ch.drop.title": "Dateien auf der Notch ablegen", "ch.drop.text": "Behalte sie in der Ablage, sende sie per AirDrop oder konvertiere und komprimiere Bilder und PDFs.",
      "ch.notes.name": "Notizen", "ch.notes.title": "Ein Notizblock, der immer da ist", "ch.notes.text": "Er sichert beim Tippen und bleibt auf deinem Mac.",
      "ch.alert.name": "Hinweise", "ch.alert.title": "Lesen, ohne wegzuklicken", "ch.alert.text": "Eine Mitteilung öffnet sich unter der Notch, mit App, Absender und Nachricht. Klick darauf, um zur App zu wechseln.",
      "ch.notifications.name": "Mitteilungen", "ch.notifications.title": "Keine Mitteilung mehr verpassen", "ch.notifications.text": "Sie öffnen sich unter der Notch und bleiben in ihrem eigenen Tab, damit du sie später lesen kannst.",
      "ch.pasha.name": "Pasha", "ch.pasha.title": "Ein Golden Retriever in deiner Notch", "ch.pasha.text": "Sein eigener Tab ist ein Garten: Füttere ihn, wirf ihm ein Spielzeug zu, bitte um einen Trick. Er kann auch auf deinem Bildschirm wohnen.",
      "ch.compact.name": "Kompakt", "ch.compact.title": "Nur eine Zeile", "ch.compact.text": "Der Kompaktmodus hält die Notch klein, wenn du weniger auf dem Bildschirm willst.",
      "ch.settings.name": "Einstellungen", "ch.settings.title": "Einstellungen, direkt da", "ch.settings.text": "Alles wird in der Notch eingestellt, so musst du nie unterbrechen, was du gerade tust.",
      "ch.tour.name": "Tour", "ch.tour.title": "Eine kurze Tour zum Start", "ch.tour.text": "Beim ersten Start wirst du herumgeführt, und jede Berechtigung wartet auf deinen Klick.",
      "nav.pasha": "Pasha", "pasha.tag": "Der Hund des Hauses", "pasha.title": "Lerne Pasha kennen.",
      "pasha.lead": "Ein Golden Retriever, der in deiner Notch wohnt. Er schwebt an einem Ballon herunter, um über deinen Bildschirm zu streifen, macht ein Nickerchen, wenn du weg bist, und sagt dir, wenn ein Meeting gleich beginnt. Optional und so leise, wie du willst.", "pasha.gardenSrc": "images/pasha/garden-en.webp", "pasha.gardenAlt": "Pashas Garten in der geöffneten Notch: sein Haus, seine Spielzeugkiste, sein Bett und seine Näpfe",
      "pasha.gardenCaption": "Sein eigener Tab: ein Garten mit Haus, Bett, Näpfen und Spielzeugkiste. Tag, Nacht, Regen und Schnee folgen deinem Wetter.", "pasha.shotNotch": "Neben der Notch, tanzend zu deiner Musik.", "pasha.shotNotchSrc": "images/pasha/real-notch-en.webp",
      "pasha.shotBalloon": "Am Ballon aus der Notch herunter.", "pasha.shotBalloonSrc": "images/pasha/real-balloon-en.webp", "pasha.shotSpeak": "Ein Hinweis, wenn ein Meeting gleich beginnt.",
      "pasha.shotSpeakSrc": "images/pasha/real-speak-en.webp", "pasha.shotButterfly": "Jagt Schmetterlinge, während du arbeitest.", "pasha.shotButterflySrc": "images/pasha/real-butterfly-en.webp",
      "pasha.home": "In der Notch oder auf deinem Bildschirm", "pasha.homeText": "Er sitzt neben der Notch oder streift am unteren Bildschirmrand umher und schwebt an einem Ballon zwischen beidem hin und her. Ab und zu legt er sich von selbst in der Notch schlafen.", "pasha.play": "Wirf ihm ein Spielzeug zu",
      "pasha.playText": "Ein Ball, ein Frisbee, seine Quietscheente: Wo es auch landet, er rennt hinterher und bringt es zurück.", "pasha.help": "Hilfsbereit, nicht anhänglich", "pasha.helpBubble": "Dein Meeting beginnt gleich",
      "pasha.helpText": "Er bringt neue Bildschirmfotos und Downloads zur Ablage, erinnert dich an Meetings, schlägt nach einer Stunde eine Pause vor und fragt nur ab und zu nach Futter oder einem Spiel.", "pasha.weather": "Passend zum Wetter gekleidet", "pasha.weatherText": "Bei Regen eine Regenjacke, bei Kälte eine Mütze, bei Sonne eine Sonnenbrille.",
      "pasha.tricks": "Tricks", "pasha.tricksText": "Pfote geben, Rolle, Drehen, Männchen machen, Platz, Gib Laut.", "pasha.pet": "Heb ihn hoch, streichel ihn",
      "pasha.petText": "Zieh ihn irgendwohin und lass los, streich mit dem Zeiger über ihn, um ihn zu streicheln, oder leg Dateien auf ihm ab, damit er sie zur Ablage bringt. Schalte ihn unter Einstellungen → Erscheinungsbild ein.", "more.title": "Und das ist noch nicht alles.", "more.search": "Suche",
      "more.searchText": "Durchsucht deine Zwischenablage, Ablage und Tabs.", "search.demo": "rechnung.pdf", "more.noteBubble": "Neue Nachricht",
      "more.note": "Mitteilungen", "more.noteText": "Jede Mitteilung erscheint in der Notch, und du kannst sie später in ihrem eigenen Tab lesen.", "more.battery": "Gerätebatterien",
      "more.batteryText": "AirPods, Tastatur und Maus, plus eine Warnung, wenn eine davon schwach wird.", "more.perm": "Du entscheidest", "more.permText": "Beim Start fragt nichts nach Berechtigungen. Jede wartet in der Tour auf deinen Klick.",
      "more.colour": "Die Farbe des Albums", "more.colourText": "Die Notch nimmt die Farbe dessen an, was du gerade hörst.", "end.title": "Lass deine Notch arbeiten.",
      "end.text": "Keine Accounts und keine Analysen in der App. Das Wetter erhält deine Gegend, auf etwa 1 km gerundet; alles andere bleibt auf deinem Mac.", "end.weather": "Wetterdaten von", "end.github": "Auf GitHub ansehen",
      "end.support": "NotchOne unterstützen", "feedback.support": "Kostenlos nutzbar. Ein Kaffee hilft, es am Laufen zu halten.", "end.brands": "Apple, Mac, MacBook, AirPods und Spotify sind Marken ihrer jeweiligen Inhaber. NotchOne steht in keiner Verbindung zu ihnen.",
      "feedback.title": "NotchOne Feedback", "feedback.heading": "Sag mir, was du denkst.", "feedback.lead": "Einen Fehler gefunden, fehlt dir eine Funktion oder willst du einfach Hallo sagen? Deine Nachricht kommt direkt bei mir an.",
      "feedback.kind": "Worum geht’s?", "feedback.bug": "Fehler", "feedback.idea": "Idee",
      "feedback.question": "Frage", "feedback.other": "Sonstiges", "feedback.message": "Deine Nachricht",
      "feedback.empty": "Schreib zuerst eine Nachricht.", "feedback.send": "In meiner Mail-App öffnen", "feedback.note": "Damit öffnet sich deine Mail-App mit der fertigen Nachricht. Gesendet wird erst, wenn du dort auf Senden drückst.",
      "feedback.direct": "Oder erreich mich direkt", "feedback.mail": "E-Mail", "feedback.copy": "Kopieren",
      "feedback.copied": "Kopiert", "feedback.linkedin": "Vernetz dich mit mir", "nav.changelog": "Änderungen",
      "changelog.title": "NotchOne – Änderungen", "changelog.heading": "Was ist neu", "changelog.lead": "Jede Beta, die neueste zuerst. NotchOne aktualisiert sich selbst; das hat jedes Update gebracht.",
    },
    es: {
      "meta.title": "NotchOne", "meta.description": "NotchOne convierte el notch del MacBook en un hogar para lo que suena, el tiempo, los archivos, la traducción y las estadísticas del sistema. Gratis, sin cuentas ni rastreo.", "nav.home": "Inicio",
      "nav.features": "Funciones", "nav.privacy": "Privacidad", "nav.support": "Comentarios",
      "nav.download": "Descargar", "privacy.href": "privacy.html", "nav.terms": "Términos",
      "terms.href": "terms.html", "hero.tag": "Gratis para tu MacBook", "hero.title": "Tu notch,<br>haciendo algo útil.",
      "hero.lead": "NotchOne muestra lo que suena, el tiempo, tus dispositivos, archivos y tareas en curso justo en el notch del MacBook. Gratis, sin cuentas y sin rastreo.", "hero.cta": "Descargar para macOS", "hero.more": "Mira lo que hace",
      "hero.note": "Beta 5, 14,6 MB. macOS 14 o posterior. Firmado y notarizado.", "demo.menu1": "Archivo", "demo.menu2": "Edición",
      "demo.menu3": "Visualización", "demo.on": "Sí", "demo.cloudy": "Nublado",
      "demo.battery": "Batería", "demo.hint": "Pruébalo:", "demo.music": "Música",
      "demo.volume": "Volumen", "demo.focus": "Concentración", "demo.note": "Notificación",
      "demo.noteTitle": "Ada: ¿Comemos?", "demo.noteBody": "Nos vemos a la una.", "demo.charge": "Cargando",
      "demo.open": "Abrir", "demo.home": "Inicio", "demo.weather": "Tiempo",
      "demo.system": "Sistema", "demo.translate": "Traducir", "demo.notes": "Notas",
      "demo.label": "Una demo funcional del notch", "demo.try": "Prueba el notch", "marquee": "En reproducción,Tiempo,Estante,AirDrop,Traducir,Portapapeles,Buscar,Sistema,Baterías de dispositivos,Notas,Notificaciones,Concentración,Volumen,Brillo,Espejo",
      "ch.label": "Funciones", "shape.notch": "Notch", "shape.pill": "Píldora",
      "ch.home.name": "Inicio", "ch.home.title": "Todo de un vistazo", "ch.home.text": "Cuando no suena nada, Inicio muestra la hora, el pronóstico y botones grandes para lo que más usas. Cuando empieza la música, pasa al frente.",
      "ch.nowplaying.name": "En reproducción", "ch.nowplaying.title": "Tu música, arriba", "ch.nowplaying.text": "Música, Spotify y navegadores, con controles y el color del álbum. Las barras junto al notch cerrado se mueven con el sonido.",
      "ch.weather.name": "Tiempo", "ch.weather.title": "El pronóstico en el notch", "ch.weather.text": "Ahora, hoy y los próximos días, en tu idioma y tus unidades.",
      "ch.system.name": "Sistema", "ch.system.title": "Tu Mac y sus dispositivos", "ch.system.text": "CPU, memoria y red con un minuto de historial, además de la batería de tus AirPods, teclado y ratón.",
      "ch.displays.name": "Pantallas", "ch.displays.title": "Tus monitores, desde el notch", "ch.displays.text": "Brillo y volumen de tus monitores externos, sus entradas, y un clic para pasar la pantalla a una consola o un PC y volver. Desactivado hasta que lo actives.",
      "ch.translate.name": "Traducir", "ch.translate.title": "Traduce lo que sea", "ch.translate.text": "⌃⌥T traduce la selección en cualquier app, en el dispositivo con los modelos de Apple.",
      "ch.drop.name": "Soltar", "ch.drop.title": "Suelta archivos en el notch", "ch.drop.text": "Guárdalos en el Estante, envíalos por AirDrop, o convierte y comprime imágenes y PDF.",
      "ch.notes.name": "Notas", "ch.notes.title": "Un bloc de notas siempre a mano", "ch.notes.text": "Se guarda mientras escribes y se queda en tu Mac.",
      "ch.alert.name": "Avisos", "ch.alert.title": "Léelo sin salir de lo que haces", "ch.alert.text": "Una notificación se abre bajo el notch, con la app, el remitente y el mensaje. Haz clic para ir a la app.",
      "ch.notifications.name": "Notificaciones", "ch.notifications.title": "No te pierdas ninguna notificación", "ch.notifications.text": "Se abren bajo el notch y se quedan en su propia pestaña, para que puedas leerlas más tarde.",
      "ch.pasha.name": "Pasha", "ch.pasha.title": "Un golden retriever en tu notch", "ch.pasha.text": "Su propia pestaña es un jardín: dale de comer, lánzale un juguete, pídele un truco. También puede vivir suelto por tu pantalla.",
      "ch.compact.name": "Compacto", "ch.compact.title": "Solo una fila", "ch.compact.text": "El modo compacto mantiene el notch pequeño cuando quieres menos cosas en pantalla.",
      "ch.settings.name": "Ajustes", "ch.settings.title": "Los ajustes, ahí mismo", "ch.settings.text": "Todo se configura dentro del notch, así que nunca dejas lo que estás haciendo.",
      "ch.tour.name": "Recorrido", "ch.tour.title": "Un breve recorrido para empezar", "ch.tour.text": "La primera vez que lo abres te enseña todo, y cada permiso espera a tu clic.",
      "nav.pasha": "Pasha", "pasha.tag": "El perro de la casa", "pasha.title": "Te presentamos a Pasha.",
      "pasha.lead": "Un golden retriever que vive en tu notch. Baja flotando en un globo para pasear por tu pantalla, se echa la siesta cuando te alejas y te avisa cuando está a punto de empezar una reunión. Opcional, y tan discreto como quieras.", "pasha.gardenSrc": "images/pasha/garden-en.webp", "pasha.gardenAlt": "El jardín de Pasha en el notch abierto: su caseta, la caja de juguetes, la cama y los cuencos",
      "pasha.gardenCaption": "Su propia pestaña: un jardín con su caseta, cama, cuencos y caja de juguetes. El día, la noche, la lluvia y la nieve siguen tu tiempo.", "pasha.shotNotch": "Junto al notch, bailando con tu música.", "pasha.shotNotchSrc": "images/pasha/real-notch-en.webp",
      "pasha.shotBalloon": "Bajando del notch en un globo.", "pasha.shotBalloonSrc": "images/pasha/real-balloon-en.webp", "pasha.shotSpeak": "Un aviso cuando está a punto de empezar una reunión.",
      "pasha.shotSpeakSrc": "images/pasha/real-speak-en.webp", "pasha.shotButterfly": "Persiguiendo mariposas mientras trabajas.", "pasha.shotButterflySrc": "images/pasha/real-butterfly-en.webp",
      "pasha.home": "En el notch o en tu pantalla", "pasha.homeText": "Se sienta junto al notch o recorre la parte inferior de tu pantalla, y flota entre ambos en un globo. De vez en cuando se asoma él solo para echarse una siesta.", "pasha.play": "Lánzale un juguete",
      "pasha.playText": "Una pelota, un frisbee, su pato de goma: caiga donde caiga, corre a por él y te lo trae.", "pasha.help": "Útil, no pesado", "pasha.helpBubble": "Tu reunión empieza pronto",
      "pasha.helpText": "Lleva las nuevas capturas y descargas al Estante, te recuerda las reuniones, te sugiere un descanso después de una hora y solo pide comida o jugar de vez en cuando.", "pasha.weather": "Vestido según el tiempo", "pasha.weatherText": "Un chubasquero con lluvia, un gorro con frío, gafas de sol con sol.",
      "pasha.tricks": "Trucos", "pasha.tricksText": "Dar la pata, rodar, girar, pedir, tumbarse, ladrar.", "pasha.pet": "Cógelo y acarícialo",
      "pasha.petText": "Arrástralo a cualquier sitio y suéltalo, pasa el puntero por encima para acariciarlo o suelta archivos sobre él para el Estante. Actívalo en Ajustes → Apariencia.", "more.title": "Y no se queda ahí.", "more.search": "Buscar",
      "more.searchText": "Busca en tu portapapeles, el Estante y las pestañas.", "search.demo": "invoice.pdf", "more.noteBubble": "Nuevo mensaje",
      "more.note": "Notificaciones", "more.noteText": "Cada notificación aparece en el notch, y puedes leerla más tarde en su propia pestaña.", "more.battery": "Baterías de dispositivos",
      "more.batteryText": "AirPods, teclado y ratón, y un aviso cuando a uno le queda poca batería.", "more.perm": "Tú decides", "more.permText": "Nada pide permiso al abrirse. Cada permiso espera a tu clic en el recorrido.",
      "more.colour": "El color del álbum", "more.colourText": "El notch adopta el color de lo que estás escuchando.", "end.title": "Pon tu notch a trabajar.",
      "end.text": "Sin cuentas ni analíticas en la app. El tiempo recibe tu zona redondeada a 1 km aproximadamente; todo lo demás se queda en tu Mac.", "end.weather": "Datos meteorológicos de", "end.github": "Ver en GitHub",
      "end.support": "Apoya a NotchOne", "feedback.support": "De uso gratuito. Un café ayuda a mantenerlo.", "end.brands": "Apple, Mac, MacBook, AirPods y Spotify son marcas comerciales de sus respectivos propietarios. NotchOne no está afiliado a ellos.",
      "feedback.title": "Comentarios sobre NotchOne", "feedback.heading": "Cuéntame qué te parece.", "feedback.lead": "¿Has encontrado un error, echas en falta una función o solo quieres saludar? Tu mensaje me llega directamente.",
      "feedback.kind": "¿De qué se trata?", "feedback.bug": "Error", "feedback.idea": "Idea",
      "feedback.question": "Pregunta", "feedback.other": "Otro", "feedback.message": "Tu mensaje",
      "feedback.empty": "Primero escribe un mensaje.", "feedback.send": "Abrir en mi app de correo", "feedback.note": "Se abrirá tu app de correo con el mensaje listo. No se envía nada hasta que pulses enviar allí.",
      "feedback.direct": "O escríbeme directamente", "feedback.mail": "Correo", "feedback.copy": "Copiar",
      "feedback.copied": "Copiado", "feedback.linkedin": "Conecta conmigo", "nav.changelog": "Cambios",
      "changelog.title": "NotchOne – Cambios", "changelog.heading": "Novedades", "changelog.lead": "Cada beta, la más reciente primero. NotchOne se actualiza solo; esto es lo que trajo cada actualización.",
    },
  };

  const root = document.documentElement;
  const read = () => { try { return localStorage.getItem("lang"); } catch { return null; } };
  const write = (lang) => { try { localStorage.setItem("lang", lang); } catch { /* private window */ } };
  const page = strings[root.lang] && root.dataset.alt ? root.lang : null; // a page that exists in one language
  const guess = () => ["tr", "de", "es"].find((lang) => navigator.language.toLowerCase().startsWith(lang)) ?? "en";
  let current = read() || guess();
  if (!strings[current]) current = "en";
  // Pages written in one language exist in English and Turkish; German and Spanish read the English one.
  const pageFor = (lang) => (lang === "tr" ? "tr" : "en");
  // The sliding highlight sits under the chosen button, however many there are.
  const markLanguage = () => {
    document.querySelectorAll("[data-lang]").forEach((button) => button.setAttribute("aria-pressed", button.dataset.lang === current));
    document.querySelectorAll(".lang").forEach((group) => {
      const buttons = [...group.querySelectorAll("[data-lang]")];
      group.style.setProperty("--n", buttons.length);
      group.style.setProperty("--i", Math.max(0, buttons.findIndex((button) => button.dataset.lang === current)));
    });
  };

  // The app's screenshots come in Turkish too; the other languages show the English ones.
  const screen = (src) => src.replace(/(-tr)?\.webp$/, current === "tr" ? "-tr.webp" : ".webp");
  window.screenFor = screen;

  const text = (key) => strings[current][key] ?? strings.en[key] ?? "";
  window.t = text;

  function apply() {
    root.lang = current;
    document.title = text(root.dataset.title ?? "meta.title");
    if (!root.dataset.title) document.querySelector('meta[name="description"]')?.setAttribute("content", text("meta.description"));
    document.querySelectorAll("[data-i18n]").forEach((node) => {
      const value = text(node.dataset.i18n);
      if (value.includes("<br>")) node.innerHTML = value;
      else node.textContent = value;
    });
    document.querySelectorAll("[data-i18n-href]").forEach((node) => node.setAttribute("href", text(node.dataset.i18nHref)));
    document.querySelectorAll("[data-i18n-label]").forEach((node) => node.setAttribute("aria-label", text(node.dataset.i18nLabel)));
    document.querySelectorAll("[data-i18n-src]").forEach((node) => node.setAttribute("src", text(node.dataset.i18nSrc)));
    document.querySelectorAll("[data-i18n-alt]").forEach((node) => node.setAttribute("alt", text(node.dataset.i18nAlt)));
    document.querySelectorAll('img[src^="images/screens/"]').forEach((node) => node.setAttribute("src", screen(node.getAttribute("src"))));
    markLanguage();
  }

  function choose(lang) {
    if (lang === current) return;
    write(lang);
    if (page && pageFor(lang) !== page) {
      location.href = root.dataset.alt;
      return;
    }
    current = lang;
    document.body.classList.add("is-switching");
    setTimeout(() => {
      apply();
      dispatchEvent(new CustomEvent("langchange"));
      document.body.classList.remove("is-switching");
    }, 200);
  }

  if (page) {
    // This page is written in one language: only its shared parts are translated here.
    if (pageFor(current) !== page) { location.replace(root.dataset.alt); return; }
    document.querySelectorAll("[data-i18n]").forEach((node) => { node.textContent = text(node.dataset.i18n); });
    document.querySelectorAll("[data-i18n-href]").forEach((node) => node.setAttribute("href", text(node.dataset.i18nHref)));
    markLanguage();
  } else {
    apply();
  }
  document.querySelectorAll("[data-lang]").forEach((button) => button.addEventListener("click", () => choose(button.dataset.lang)));
})();
