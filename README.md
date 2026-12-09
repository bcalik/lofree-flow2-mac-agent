# Lofree Flow 2 for Mac Agent

Lofree Flow 2 for Mac (84 tuş) klavyesini, kapağı kapalı MacBook + Apple Studio Display XDR kurulumunda bir Apple klavyesi gibi çalıştırmak için notlar ve ayarlar.

İki LaunchAgent ile çalışır; klavye değiştirirken hiçbir ayara dokunmak gerekmez:

1. **Parlaklık:** Lofree'nin F1/F2 tuşları Studio Display'in parlaklığını değiştirir. Bunun için gereken `hidutil` tuş eşlemesi otomatik uygulanır.
2. **Pencere değiştirme** (`lofree-agent`): Apple klavyesinde ⌘ + `§` (1'in solundaki tuş), Lofree'deki ⌘ + `` ` `` gibi aynı uygulamanın pencereleri arasında geçiş yapar. ABC ve Türkçe düzende çalışır.
3. **İnce ses ayarı** (`lofree-agent`): Ses tuşları ve Lofree'nin ses slider'ı sesi çeyrek adımla (1/64) değiştirir.
4. **Türkçe düzende `` ` ``** (`lofree-agent`): Turkish-QWERTY-PC düzenindeyken Lofree'de 1'in solundaki tuş `<` yerine `` ` `` yazar.

## Dosyalar

| Dosya | Görevi |
|---|---|
| `bin/apply-mapping.sh` | Lofree bağlıysa ve eşleme yoksa parlaklık eşlemesini uygular. Birden fazla kez çalışması sorun değil. |
| `agent/lofree-agent.swift` | Arka plan ajanı: ⌘ + keycode 10'u (`§`) ⌘ + keycode 50'ye (`` ` ``) çevirir; ses tuşlarını çeyrek adıma çevirir; Türkçe düzende Lofree'nin 1'in solundaki tuşuna `` ` `` yazdırır. |
| `bin/set-window-shortcut.sh` | "Move focus to next window" kısayolunu klavye düzeninden bağımsız ⌘ + keycode 50 yapar. Sistem Ayarları'ndan bu kısayolu değiştirirsen yeniden çalıştır. |
| `launchd/app.elcano.keymapper.plist` | Parlaklık LaunchAgent şablonu: oturum açılışında ve 10 saniyede bir çalışır. |
| `launchd/app.elcano.keymapper.lofree-agent.plist` | `lofree-agent`'ın LaunchAgent şablonu: sürekli çalışır. |
| `install.sh` | Ajanı derler (kaynak değiştiyse), şablonları doldurur, iki LaunchAgent'ı kurup yükler. |
| `uninstall.sh` | İki LaunchAgent'ı da kaldırır, Lofree'deki eşlemeyi temizler. |
| `tools/keycap.swift` | Teşhis aracı: tuşların gönderdiği HID kodlarını gösterir. |
| `tools/via-dump.swift` | Teşhis aracı: Lofree'nin bütün katmanlarındaki tuş atamalarını VIA üzerinden sadece okuyarak listeler. |
| `via/Flow2_84_OE927_Mac-Keymap_VIA.json` | Lofree'nin sitesinden indirilen VIA tanım dosyası (usevia.app'e yüklemek için). |
| `via/flow2_lofree_default.layout.json` | VIA'da hiçbir şey değiştirilmeden önce alınan tuş haritası yedeği (VIA → Load Saved Layout ile geri yüklenir). |
| `via/keymap-2026-12-08-factory.txt` | Aynı haritanın `tools/via-dump.swift` ile alınmış okunabilir listesi. |
| `via/flow2_lofree_custom.layout.json` | Şu an klavyede olan, özelleştirilmiş tuş haritasının VIA yedeği. |
| `build/` | Derlenmiş ajan (`install.sh` oluşturur). |

## Kurulum, kaldırma, durum

```bash
./install.sh
```

```bash
./uninstall.sh
```

```bash
launchctl print gui/$(id -u)/app.elcano.keymapper | grep -E 'state|runs|last exit code|run interval'
```

```bash
launchctl print gui/$(id -u)/app.elcano.keymapper.lofree-agent | grep -E 'state|pid|runs|last exit code'
```

```bash
hidutil property --matching '{"VendorID":14477,"ProductID":40}' --get UserKeyMapping
```

```bash
tail ~/Library/Logs/keymapper.log
```

LaunchAgent'lar bu klasördeki dosyaları mutlak yoluyla çalıştırır. Klasörü taşırsan `./install.sh`'ı yeniden çalıştır.

### Erişilebilirlik izni

`lofree-agent` tuş olaylarını değiştirdiği için Erişilebilirlik izni ister. İlk çalıştığında macOS bir izin penceresi açar. Pencere çıkmazsa izni elle ver: Sistem Ayarları → Gizlilik ve Güvenlik → Erişilebilirlik → `lofree-agent`'ı aç. Listede yoksa `+` ile `build/lofree-agent` dosyasını ekle.

Ajan izni bekler, izin verilince kendiliğinden başlar. Log'da `running` satırını görürsün.

Ajan yeniden derlenirse (kaynak dosya değişince `install.sh` derler) macOS onu yeni bir uygulama sayar ve izni yeniden vermek gerekir. Eski giriş listede kalabilir; onu kaldırıp yenisini aç.

## Bulgular (8 Aralık 2026)

### F1/F2: parlaklık

| Klavye | F1/F2'nin gönderdiği | macOS'un yönlendirdiği yer |
|---|---|---|
| MacBook'un kendi klavyesi | Apple TopCase kodu (`0x00FF/0x05`, `0x00FF/0x04`) | Dahili ekran |
| Magic Keyboard | Apple vendor kodu (`0xFF01/0x21`, `0xFF01/0x20`) | Harici Apple ekran |
| Lofree | Standart Consumer kodu (`0x0C/0x70`, `0x0C/0x6F`) | Dahili ekran (kapak kapalıyken etkisiz) |

Çözüm: Lofree'nin Consumer kodları, sadece Lofree için Magic Keyboard'un Apple kodlarına eşleniyor:

| Kaynak | Hedef |
|---|---|
| `0x0C/0x6F` Brightness Up (F2) | `0xFF01/0x20` |
| `0x0C/0x70` Brightness Down (F1) | `0xFF01/0x21` |

Not: Eşleme varken Control Center loglarında parlaklık kaydı görünmüyor. Çalışıp çalışmadığını ekranın kendisine bakarak anla.

### F3: Mission Control

Lofree, fn'siz F3'te **⌃↑** gönderiyor; bu Mission Control'ün varsayılan kısayolu. Mission Control kısayolu F3'e bağlıyken fn'siz F3 hiçbir şey açmıyordu. Kısayol, Sistem Ayarları → Klavye → Klavye Kısayolları → Mission Control altında elle ⌃↑'e geri alındı. fn+F3 düz F3 gönderir. Apple klavyelerinde F3 de çalışıyor (aşağıya bak).

### ⌘`: aynı uygulamanın pencereleri arasında geçiş

Aynı fiziksel tuş (1'in solu) iki klavyede farklı keycode gönderiyor:

| Klavye | 1'in solundaki tuş | Sol Shift'in yanındaki tuş |
|---|---|---|
| Lofree (ANSI, ABD) | keycode 50 (`` ` ``) | (bu tuş yok) |
| Apple klavyeleri (ISO, Türkçe Q) | keycode 10 (ABC'de `§`, Turkish-QWERTY-PC'de `"`) | keycode 50 |

"Move focus to next window" kısayolu macOS'ta tek bir tuşa bağlanabiliyor. Önceden keycode 10'a bağlıydı, bu yüzden Lofree'de ⌘` çalışmıyordu. Şimdiki düzen:

- **Kısayol:** ⌘ + keycode 50, karaktersiz (`bin/set-window-shortcut.sh`). Sistem Ayarları kısayolu kaydederken karakteri de saklar (`` ` ``). Karakter saklıysa macOS eşleştirmeyi karakterle yapar ve Turkish-QWERTY-PC düzeninde `` ` `` yazan bir tuş olmadığı için kısayol orada hiç çalışmaz. Karaktersiz kısayol her düzende tuşa göre eşleşir. Kısayolu Sistem Ayarları'ndan değiştirirsen script'i yeniden çalıştır.
- **Apple klavyesi:** ⌘§'yi `lofree-agent` ⌘`'e çevirir. Olayın keycode'unu yerinde değiştirmek yetmiyor: uygulamalar `` ` `` görüyor ama macOS sistem kısayollarını orijinal tuşa göre eşleştiriyor. Bu yüzden ajan orijinal basışı atıp yerine yeni bir ⌘` olayı gönderiyor.
- **Lofree:** Hiç keycode 10 göndermediği için ajandan etkilenmez; ⌘` doğrudan kısayolu tetikler.

Yan etki: Apple klavyesinde ⌘§ (ABC) / ⌘" (Turkish-QWERTY-PC) kısayolları uygulamalara ⌘` olarak gider.

### Lofree'de Türkçe düzende `` ` ``

Turkish-QWERTY-PC düzeninde `` ` `` yazan düz bir tuş yok (sadece ⌥ + `,` ölü tuşu, ardından boşluk). Lofree'de 1'in solundaki tuş (keycode 50) bu düzende `<` yazar. `lofree-agent`, sadece ANSI klavyelerde (Lofree), düzen Turkish-QWERTY-PC iken ve ⌘ ⌃ ⌥ ⇧ basılı değilken bu tuşun yazdığı karakteri `` ` `` yapar.

- Karar tuşa basıldığı anda verilir; tuş basılı tutulup tekrarlarken ve bırakılırken değişmez. ⌘` ile başlayan bir basış, ⌘ önce bırakılsa bile `` ` `` yazmaz.
- Seçili düzen önbellekte tutulur ve sadece düzen değişince yeniden okunur. İlk denemede düzen her basışta okunuyordu; ⌘` ile pencere değiştirirken takılma oluyordu ve geri alınmıştı.
- ⇧ ile basınca yine `>` yazar. `>` ⌥1 ile de yazılır.
- Lofree'de Türkçe düzende `<` yazılamaz: bu düzende `<` yazan diğer tuşlar ISO ve JIS klavyelere özgü. Gerekirse ABC düzeninde ⇧, kullan.
- Apple klavyeleri (ISO) etkilenmez; sol Shift'in yanındaki tuş `<` yazmaya devam eder. ABC düzeninde Lofree'nin bu tuşu zaten `` ` `` yazar.
- Ajan şimdilik bu tuşun her basışını log'a yazıyor (`trace: kc50 …` satırları; basış/bırakış, değiştirici tuşlar, karar). Başka tuş kaydedilmez. Kapatmak için `agent/lofree-agent.swift`'te `traceGraveKey = false` yapıp `./install.sh` çalıştır (izni yeniden vermek gerekir).
Kısayolu değiştirirken Klavye Kısayolları'ndaki "Restore Defaults" butonunu kullanma: bütün kısayolları sıfırlar.

### Mission Control

Varsayılan ⌃↑ iki klavyede de çalışıyor: Lofree F3'te ⌃↑ gönderiyor, Apple klavyelerinin F3'ü kendi Mission Control kodunu kullanıyor.

### Ses slider'ı ve ince ses ayarı

Lofree'nin sağ kenarındaki dokunmatik ses slider'ı, ses tuşlarıyla aynı Consumer "Volume Up/Down" kodunu gönderiyor. Ama küçük bir kaydırmada art arda 3–4 basış gönderiyor (~0,3–0,6 sn). macOS her basışta sesi 1/16 değiştirdiği için en küçük kaydırma sesi %20–25 oynatıyordu. Slider'ın hassasiyeti firmware'de; VIA ile değiştirilemiyor.

`lofree-agent` bütün ses artırma/azaltma olaylarına (her klavye ve slider) ⌥⇧ ekliyor. macOS bu durumda sesi çeyrek adımla (1/64) değiştiriyor ve ses göstergesinde de öyle görünüyor. Sessiz tuşuna dokunulmuyor. Slider'ı tamamen kapatmak için: fn + Space, 3 saniye.

### Lofree F satırı modu: fn + Home

**F tuşları birden fn ile çalışmaya başlarsa (parlaklık, ses vb. için fn gerekirse) fn + Home'a bir kez bas.** Bu kısayol kılavuzda yok; klavyenin tuş haritasından bulundu. VIA'daki adı "TRIGGER" (`CUSTOM(0)`).

Fabrika ayarında bu kısayol **fn + Tab**. Kazara basıldığı için VIA ile fn + Home'a taşındı; fn + Tab artık normal Tab. Fabrika sıfırlamasından sonra yine fn + Tab olur.

VIA ile yapılan değişiklikler (fabrika haritasına göre, `via/flow2_lofree_custom.layout.json`):

| Tuş | Fabrika | Şimdi |
|---|---|---|
| F11 | Ses − | Sessiz |
| F12 | Ses + | Ses − |
| pts (Del'in solu) | `CUSTOM(13)`: ekran görüntüsü | Ses + |
| fn + Home | ▽ (Home) | `CUSTOM(0)`: TRIGGER, F satırı modu |
| fn + Tab | `CUSTOM(0)`: TRIGGER | ▽ (Tab) |

Ekran görüntüsü fabrikadaki gibi fn + pts'te (`CUSTOM(14)`).

Kayıtlı tuş haritası "medya önce": düz basışta F satırı medya, fn ile F1–F12. TRIGGER bu satırı firmware içinde ters çeviriyor; kayıtlı harita değişmiyor. Klavyeyi kapatıp açmak durumu sıfırlamıyor.

Fabrika haritası, okuma tarihi 8 Aralık 2026 (`swift tools/via-dump.swift`, VIA protocol 12, 6 katman):

| Kısayol | İşlev |
|---|---|
| F1 / F2 | Parlaklık − / + (fn ile F1 / F2) |
| F3 | Multi-Screen: ⌃↑ gönderir (Mission Control) |
| F4 | Search |
| F5 / F6 | Klavye ışığı − / + (klavyenin içinde işlenir, Mac'e kod gitmez) |
| F7–F12 | Önceki, Oynat, Sonraki, Sessiz, Ses −, Ses + |
| pts / fn + pts | Ekran görüntüsü |
| fn + del | Kilit |
| fn + Tab | F satırı modunu değiştirir (TRIGGER). Şu an fn + Home'da. |
| fn + 1 / 2 / 3 | Bluetooth cihaz seçimi |
| fn + 4 | 2.4G modu |
| fn + Space | Dokunmatik şeridi aç/kapat (3 sn) |
| fn + ← / → | Ortam ışığı |
| fn + B | NKRO aç/kapat |
| fn + Sol Shift + 2 | Lofree'ye özel, işlevi bilinmiyor |
| ⚠️ fn + Sol Shift + Esc | Bootloader modu: klavye çıkarılıp takılana kadar yazmaz |
| ⚠️ fn + Sol Shift + Backspace | Fabrika sıfırlaması (fn + Backspace + Sol Shift de aynı) |

### VIA

VIA bir web uygulaması; Chrome'da çalışır (Safari'de çalışmaz) ve klavye kablolu bağlı olmalı:

1. https://usevia.app adresini aç.
2. Settings sekmesinde "Show Design tab"ı aç.
3. Design sekmesinde "Load Draft Definition" ile `via/Flow2_84_OE927_Mac-Keymap_VIA.json` dosyasını yükle.
4. Configure sekmesine geç ve Chrome sorunca klavyeye izin ver.

### Yedek ve geri yükleme

VIA'da yapılan her değişiklik anında klavyeye yazılır. Bozulursa:

1. **VIA yedeği:** VIA → sol kenardaki disket simgesi → **Load Saved Layout**. `via/flow2_lofree_custom.layout.json` şu anki özelleştirilmiş hale, `via/flow2_lofree_default.layout.json` fabrika haritasına döndürür. Yeni değişikliklerden önce **Save Current Layout** ile yeni bir yedek alıp `via/`'ya koy.
2. **Başvuru listesi:** `via/keymap-2026-12-08-factory.txt` hangi tuşun neye atandığını gösterir; elle düzeltirken kullanılır.
3. **Fabrika sıfırlaması:** fn + Sol Shift + Backspace, 3 saniye. Bluetooth eşleşmelerini de siler ve F satırı modunu başa döndürür.

Mac'teki ayarlar (parlaklık eşlemesi, `lofree-agent`, ⌘` kısayolu) bunlardan etkilenmez.

### Diğer notlar

- macOS Lofree'yi genel HID sürücüsüyle tanıyor. Apple klavyelerindeki F tuşu çeviri tablosu (`FnFunctionUsageMap`) onda yok. F satırının fn'siz ne göndereceğine klavyenin firmware'i karar veriyor.
- Lofree, QMK/VIA klavyelerinin kullandığı raw HID arayüzünü (`0xFF60/0x61`) sunuyor. Tuşlar muhtemelen VIA ile firmware düzeyinde yeniden atanabilir. Ama VIA Apple'a özel kodları gönderemez, bu yüzden parlaklık için bu eşleme yine gerekli.
- macOS Lofree'yi ANSI (40) klavye tipiyle kaydetmiş.
- Sistemde etkin başka bir tuş eşleme aracı yok. `~/.config/karabiner` klasörü 2020'den kalma ve Karabiner kurulu değil.

## Teşhis aracı

`tools/keycap.swift`, Lofree'nin gönderdiği ham HID kodlarını ve macOS'un bunlardan ürettiği olayları gösterir. Sadece dinler; harf ve rakam tuşlarını kaydetmez. Esc'ye basınca ya da 3 dakika sonra kapanır. Çalıştığı terminal uygulamasının Giriş İzleme (Input Monitoring) izni olmalı.

```bash
swift tools/keycap.swift
```

Ham HID kodları eşlemeden önce okunur. Bu yüzden eşleme varken de F1/F2 Consumer kodu olarak görünür.

## Sınırlamalar

- Bluetooth ya da 2.4 GHz bağlantıda Lofree farklı VendorID/ProductID ile görünebilir. O zaman `bin/apply-mapping.sh` içindeki `MATCH` değerini güncelle. Kimliği görmek için:

  ```bash
  hidutil list | grep -i lofree
  ```

- Eşleme, Lofree'deki diğer `UserKeyMapping` girdilerinin üzerine yazar.
- Klavye takıldıktan sonra eşleme en geç ~10 saniye içinde uygulanır.
