<p align="center">
  <img src="DevClipboard/Resources/logo.png" width="128" height="128" alt="DevClipboard Logo" />
</p>

<h1 align="center">DevClipboard</h1>

<p align="center">
  macOS 14.0+ (Sonoma / Sequoia) için SwiftUI ve AppKit (<code>NSPanel</code>) ile geliştirilmiş, geliştirici odaklı akıllı pano yöneticisi ve terminal snippet kasası.
</p>

<p align="center">
  <a href="https://github.com/bkaynar/BK-DevClipboard/releases/latest"><strong>Son Sürümü İndir (v1.0.0)</strong></a> ·
  <a href="DevClipboard/README.md">English Documentation</a>
</p>

---

## Öne Çıkan Özellikler

- **Menü Çubuğu Uygulaması (`LSUIElement`):** Dock'ta yer kaplamadan yalnızca macOS menü çubuğunda sessizce çalışır.
- **Spotlight / Raycast Tarzı Yüzen Panel (`760 × 480`):** `.ultraThinMaterial` saydamlığına sahip, aktif ekranda ortalanan ve mevcut uygulamanın odağını kalıcı olarak çalmayan `.nonactivatingPanel` / `.floating` `NSPanel`.
- **Akıllı Geliştirici İçerik Algılama ve Dönüştürme:**
  - **JSON:** `JSONSerialization` ile doğrulama, tek tıkla **Pretty Print** (biçimlendirme), **Minify** (küçültme) ve `SF Mono` önizleme.
  - **JWT:** 3 parçalı Base64URL token'ları (`header.payload.signature`) otomatik çözümler; `Header` ve `Payload` alanlarını biçimlendirilmiş JSON olarak gösterir, `iat` ve `exp` Unix zaman damgalarını okunabilir tarihe çevirerek **Valid / Expired** rozeti sunar.
  - **Base64:** En az 16 karakterli geçerli ve okunabilir UTF-8 Base64 metinlerini otomatik algılar; tek tıkla **Decode** ve **Encode** desteği sağlar.
  - **Terminal Komutu / Kod / URL / Düz Metin:** `git`, `docker`, `ssh`, `curl`, `npm`, `php`, `flutter` gibi CLI öneklerini ve URL'leri otomatik tanır; URL'ler için doğrudan tarayıcıda açma aksiyonu sunar.
- **Hızlı Terminal Snippet'leri:** Sık kullanılan komutları (`docker system prune -af`, `lsof -i :3000` vb.) etiketleyerek saklayın, sabitleyin, başlık/etiket/komut ile arayın ve tek tuşla kopyalayıp yapıştırın.
- **Klavye Odaklı Deneyim:** Özelleştirilebilir genel kısayol (`⌘⇧V`), açılışta anında arama odağı, ok tuşlarıyla gezinme, `Return` ile kopyalama/yapıştırma, `⌘1`–`⌘9` ile hızlı kopyalama ve `Esc` ile kapatma.
- **Yerel JSON Depolama:** Pano geçmişi (varsayılan 100 kayıt, ayarlardan 10–1000 arası değiştirilebilir) ve snippet'ler `~/Library/Application Support/DevClipboard/` altında JSON olarak saklanır. Tekrarlanan kopyalamalarda çoğaltma yerine mevcut kayıt en üste taşınır.

---

## Kurulum

### Seçenek 1 — Hazır Paket ile Kurulum (Apple Silicon, macOS 14.0+)

1. [Releases](https://github.com/bkaynar/BK-DevClipboard/releases/latest) sayfasından **`DevClipboard-v1.0.0-arm64.dmg`** (veya `.zip`) dosyasını indirin.
2. `DevClipboard.app` uygulamasını **Applications** klasörüne sürükleyin.
3. Uygulama ad-hoc imzalı olduğu için macOS Gatekeeper ilk açılışta uyarı verirse terminalde şu komutu çalıştırın:
   ```bash
   xattr -cr /Applications/DevClipboard.app
   ```
4. Uygulamayı açın ve istediğiniz yerden `⌘⇧V` kısayoluyla çağırın.

### Seçenek 2 — Kaynak Koddan Tek Komutla Kurulum

```bash
git clone https://github.com/bkaynar/BK-DevClipboard.git
cd BK-DevClipboard
./install.sh
```

`install.sh` betiği:
- Gerekirse `Resources/logo.png` dosyasından `Resources/AppIcon.icns` ikonunu üretir,
- Release modunda `DevClipboard` ikilisini derler (internet varsa `sindresorhus/KeyboardShortcuts` paketiyle, çevrimdışı ortamda otomatik yerleşik Carbon kısayol yedeğiyle),
- `DevClipboard.app` paketini oluşturup ad-hoc imzalar, `/Applications/DevClipboard.app` altına kurar ve başlatır.

### Seçenek 3 — Swift Package Manager / Xcode ile Geliştirme

```bash
cd DevClipboard
swift build
swift test
swift run DevClipboard
```

Çevrimdışı ortamda derlemek ve test çalıştırmak için:

```bash
cd DevClipboard
DEVCLIPBOARD_OFFLINE=1 swift build
DEVCLIPBOARD_OFFLINE=1 swift test
```

> **Xcode App Projesi İçin Notlar:**
> - **SPM Bağımlılığı:** `https://github.com/sindresorhus/KeyboardShortcuts` (`2.0.0` ve üzeri) paketini hedefe ekleyin.
> - **`Info.plist`:** Dock ikonunu gizlemek için `LSUIElement = true` ([Info.plist](DevClipboard/Resources/Info.plist)).
> - **Entitlements / App Sandbox:** İsteğe bağlı **Auto-Paste on Select** (`CGEvent` ile aktif uygulamaya `⌘V` gönderme) özelliğinin çalışması için App Sandbox devre dışı olmalıdır (`com.apple.security.app-sandbox = false`, [DevClipboard.entitlements](DevClipboard/Resources/DevClipboard.entitlements)).

---

## Otomatik Yapıştırma (Erişilebilirlik İzni)

Varsayılan olarak bir öğe seçildiğinde panoya kopyalanır ve panel kapanır. Seçilen öğenin doğrudan aktif uygulamaya yapıştırılması için:

1. Menü çubuğundan **DevClipboard → Settings...** (`⌘,`) penceresini açın.
2. **Auto-Paste on Select** seçeneğini etkinleştirin.
3. **Grant Accessibility Access** butonuna tıklayın (veya **Sistem Ayarları → Gizlilik ve Güvenlik → Erişilebilirlik** altından **DevClipboard**'a izin verin).

---

## Klavye Kısayolları

| Kısayol | İşlev |
| --- | --- |
| `⌘⇧V` | Yüzen DevClipboard panelini her yerden aç/kapat (Ayarlar'dan değiştirilebilir) |
| `↑` / `↓` | Arama kutusundan çıkmadan kayıtlar veya snippet'ler arasında gezin |
| `Return` | Seçili öğeyi (veya aktif dönüştürülmüş çıktıyı) kopyala ve paneli kapat |
| `⌘1` – `⌘9` | Listedeki ilk 9 öğeyi tek tuşla kopyala ve kapat |
| `Esc` | Arama metnini temizle veya paneli kapat |
| `⌘,` | Ayarlar penceresini aç (menü çubuğundan) |
| `⌘Q` | Uygulamadan çık (menü çubuğundan) |

---

## Proje Mimarisi

```text
BK-DevClipboard/
├── install.sh                               # Kök dizin kurulum kısayolu
└── DevClipboard/
    ├── App/
    │   ├── DevClipboardApp.swift            # @main MenuBarExtra, Settings sahnesi ve AppDelegate
    │   ├── FloatingPanelManager.swift       # Non-activating yüzen NSPanel yöneticisi
    │   └── HotkeyManager.swift              # KeyboardShortcuts + Carbon (⌘⇧V) yedeği
    ├── Models/
    │   ├── ContentType.swift                # ContentType & FilterTab tanımları
    │   ├── ClipboardItem.swift              # ClipboardItem, ContentMetadata, JWTDetails
    │   └── Snippet.swift                    # Snippet modeli ve varsayılan CLI snippet'leri
    ├── Services/
    │   ├── ClipboardMonitor.swift           # 0.5 sn NSPasteboard changeCount izleyici
    │   ├── ContentAnalyzer.swift            # JSON, JWT, Base64, CLI, URL ve kod çözümleyici
    │   ├── StorageService.swift             # Application Support altında atomik JSON depolama
    │   └── PasteService.swift               # Pano yazma + isteğe bağlı CGEvent ⌘V yapıştırma
    ├── ViewModels/
    │   └── ClipboardViewModel.swift         # @MainActor @Observable durum, filtreleme, CRUD
    ├── Views/
    │   ├── MainPanelView.swift              # 760×480 bölünmüş yüzen panel ve klavye kontrolü
    │   ├── ItemRowView.swift                # Tip rozetli, zaman damgalı liste satırı
    │   ├── DetailPreviewView.swift          # Canlı SF Mono inceleyici ve bağlamsal aksiyonlar
    │   ├── SnippetsView.swift               # Bölünmüş snippet kasası ve satır içi düzenleyici
    │   └── SettingsView.swift               # Kısayol kaydedici, limit, izinler ve geçmiş temizleme
    ├── Resources/
    │   ├── Info.plist                       # LSUIElement=true, macOS 14.0+ ayarları
    │   ├── DevClipboard.entitlements        # Auto-Paste için App Sandbox kapalı yapılandırma
    │   ├── AppIcon.icns                     # macOS uygulama ikonu
    │   └── logo.png                         # 1024×1024 kaynak logo
    ├── Tests/DevClipboardTests/             # Birim testleri (26 test)
    ├── Package.swift
    └── install.sh                           # Release derleme, .app paketleme, imzalama ve kurulum
```

---

## Gereksinimler

- **macOS 14.0** (Sonoma) veya üzeri (Apple Silicon / Intel kaynak derleme destekli)
- Kaynaktan derleme için **Xcode 15+** / **Swift 5.9+**
