// The Changes page: each release's notes in every language, newest first. The same notes
// are in the app (WhatsNew.swift), which shows them in the notch after an update.
(() => {
  const releases = [
    {
      label: { en: "Beta 3", tr: "Beta 3", de: "Beta 3", es: "Beta 3" },
      date: "2026-12-18",
      items: {
        en: [
          "Pasha moves more smoothly, has new moments like sniffing, yawning and chasing his tail, and wears his outfit in every pose.",
          "Pasha stands on the Dock and on top of your windows, and rides along when you move one.",
          "Volume and brightness right on Home, next to new, simpler buttons.",
          "A cleaner look: the glass flows out of the notch without a frame, and Home and Now Playing use their room better.",
          "Fixes: downloads no longer land on Pasha twice, the Privacy page shows each permission as it really is and opens the right place in System Settings, and displays without a notch now get the pill shape.",
        ],
        tr: [
          "Pasha daha akıcı hareket ediyor; koklama, esneme, kuyruk kovalama gibi yeni anları var ve kıyafetini her pozda giyiyor.",
          "Pasha artık Dock'un ve pencerelerinin üstünde duruyor; bir pencereyi taşıdığında onunla birlikte gidiyor.",
          "Ses ve parlaklık artık ana sayfada, yenilenen sade düğmelerin yanında.",
          "Daha temiz bir görünüm: cam, çerçevesiz şekilde notch'tan akıyor; ana sayfa ve Şimdi Çalıyor alanı daha iyi kullanıyor.",
          "Düzeltmeler: indirilenler artık Pasha'ya iki kez düşmüyor, Gizlilik sayfası her iznin gerçek durumunu gösterip Sistem Ayarları'nda doğru yeri açıyor, notch'u olmayan ekranlar artık hap şeklini alıyor.",
        ],
        de: [
          "Pasha bewegt sich flüssiger, hat neue Momente wie Schnüffeln, Gähnen und Schwanzjagen und trägt sein Outfit in jeder Pose.",
          "Pasha steht auf dem Dock und auf deinen Fenstern und fährt mit, wenn du eins verschiebst.",
          "Lautstärke und Helligkeit direkt auf der Startseite, neben neuen, schlichteren Tasten.",
          "Ein klareres Aussehen: Das Glas fließt ohne Rahmen aus der Notch, und Startseite und Wiedergabe nutzen ihren Platz besser.",
          "Fehlerbehebungen: Downloads landen nicht mehr doppelt bei Pasha, die Datenschutzseite zeigt jede Berechtigung so, wie sie wirklich ist, und öffnet die richtige Stelle in den Systemeinstellungen, und Bildschirme ohne Notch bekommen jetzt die Pillenform.",
        ],
        es: [
          "Pasha se mueve con más fluidez, tiene nuevos momentos como olfatear, bostezar y perseguirse la cola, y lleva su atuendo en todas las poses.",
          "Pasha se sube al Dock y encima de tus ventanas, y se va con ella cuando mueves una.",
          "Volumen y brillo directamente en Inicio, junto a botones nuevos y más sencillos.",
          "Un aspecto más limpio: el cristal sale del notch sin marco, e Inicio y Reproduciendo aprovechan mejor su espacio.",
          "Correcciones: las descargas ya no caen dos veces sobre Pasha, la página de Privacidad muestra cada permiso tal como está y abre el lugar correcto en Ajustes del Sistema, y las pantallas sin notch ahora tienen la forma de píldora.",
        ],
      },
    },
    {
      label: { en: "Beta 2", tr: "Beta 2", de: "Beta 2", es: "Beta 2" },
      date: "2026-12-17",
      items: {
        en: [
          "A new setup tour: pick the look, size, screens, tabs, Pasha and your monitors right in the notch.",
          "NotchOne now speaks German and Spanish.",
          "The glass colour shows clearly; with album tint on, the album's colour takes over while music plays.",
          "Name your monitor's inputs right in the notch.",
          "In Pasha's garden you can pick a toy to play with, and he wears his outfit out on the screen too.",
          "Fixes: menus in Settings no longer close the notch, switching the language and opening at login work again, and Settings tells you when a permission is missing.",
        ],
        tr: [
          "Yeni kurulum turu: görünümü, boyutu, ekranları, sekmeleri, Pasha'yı ve monitörlerini doğrudan notch'ta seç.",
          "NotchOne artık Almanca ve İspanyolca da konuşuyor.",
          "Cam rengi artık belirgin; albüm rengi açıksa müzik çalarken albümün rengi geçerli olur.",
          "Monitör girişlerine doğrudan notch'ta ad ver.",
          "Pasha'nın bahçesinde oynamak için oyuncak seçebilirsin; ekranda gezerken de kıyafetini giyer.",
          "Düzeltmeler: Ayarlar'daki menüler artık notch'u kapatmıyor, dil değiştirme ve oturum açılışında başlatma yeniden çalışıyor, eksik bir izin olduğunda Ayarlar bunu söylüyor.",
        ],
        de: [
          "Eine neue Einrichtungstour: Wähle Aussehen, Größe, Bildschirme, Tabs, Pasha und deine Monitore direkt in der Notch.",
          "NotchOne spricht jetzt auch Deutsch und Spanisch.",
          "Die Glasfarbe ist jetzt deutlich zu sehen; mit Albumfarbe übernimmt die Farbe des Albums, solange Musik läuft.",
          "Benenne die Eingänge deiner Monitore direkt in der Notch.",
          "In Pashas Garten kannst du ein Spielzeug zum Spielen wählen, und auch auf dem Bildschirm trägt er sein Outfit.",
          "Fehlerbehebungen: Menüs in den Einstellungen schließen die Notch nicht mehr, Sprachwechsel und das Öffnen beim Anmelden funktionieren wieder, und die Einstellungen sagen dir, wenn eine Berechtigung fehlt.",
        ],
        es: [
          "Un nuevo recorrido de configuración: elige el aspecto, el tamaño, las pantallas, las pestañas, a Pasha y tus monitores directamente en el notch.",
          "NotchOne ahora también habla alemán y español.",
          "El color del cristal ahora se ve con claridad; con el color del álbum activado, manda el color del álbum mientras suena música.",
          "Pon nombre a las entradas de tus monitores directamente en el notch.",
          "En el jardín de Pasha puedes elegir un juguete para jugar, y también lleva su atuendo cuando pasea por la pantalla.",
          "Correcciones: los menús de Ajustes ya no cierran el notch, el cambio de idioma y la apertura al iniciar sesión vuelven a funcionar, y Ajustes te avisa cuando falta un permiso.",
        ],
      },
    },
    {
      label: { en: "Beta 1", tr: "Beta 1", de: "Beta 1", es: "Beta 1" },
      date: "2026-12-17",
      items: {
        en: [
          "The first beta: NotchOne carries beta numbers until the 1.0 launch.",
          "A longer tour that sets things up as you go.",
          "Many fixes in Settings.",
        ],
        tr: [
          "İlk beta: NotchOne 1.0 tanıtımına kadar beta numaralarıyla ilerliyor.",
          "Kurulumu adım adım yaptıran daha kapsamlı bir tur.",
          "Ayarlar'da birçok düzeltme.",
        ],
        de: [
          "Die erste Beta: Bis zum Start von 1.0 trägt NotchOne Beta-Nummern.",
          "Eine ausführlichere Tour, die alles unterwegs einrichtet.",
          "Viele Korrekturen in den Einstellungen.",
        ],
        es: [
          "La primera beta: NotchOne usa números de beta hasta el lanzamiento de la 1.0.",
          "Un recorrido más completo que lo configura todo sobre la marcha.",
          "Muchas correcciones en Ajustes.",
        ],
      },
    },
  ];

  const list = document.getElementById("releases");
  if (!list) return;

  function render() {
    const lang = document.documentElement.lang in releases[0].items ? document.documentElement.lang : "en";
    const format = new Intl.DateTimeFormat(lang, { day: "numeric", month: "long", year: "numeric" });
    list.replaceChildren(...releases.map((release) => {
      const tile = document.createElement("section");
      tile.className = "tile release";
      const title = document.createElement("h2");
      title.textContent = release.label[lang];
      const date = document.createElement("time");
      date.dateTime = release.date;
      date.textContent = format.format(new Date(`${release.date}T12:00:00`));
      const items = document.createElement("ul");
      items.append(...release.items[lang].map((text) => {
        const item = document.createElement("li");
        item.textContent = text;
        return item;
      }));
      tile.append(title, date, items);
      return tile;
    }));
  }

  render();
  addEventListener("langchange", render);
})();
