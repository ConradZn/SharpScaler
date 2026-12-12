import Foundation

enum SharpLang: String, CaseIterable, Identifiable {
    case en, cs, sk, de, fr, es, it, pl, pt, nl, sv, tr, uk, ja, ko, zh

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .en: return "English"
        case .cs: return "Čeština"
        case .sk: return "Slovenčina"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .es: return "Español"
        case .it: return "Italiano"
        case .pl: return "Polski"
        case .pt: return "Português"
        case .nl: return "Nederlands"
        case .sv: return "Svenska"
        case .tr: return "Türkçe"
        case .uk: return "Українська"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .zh: return "中文"
        }
    }

    var shortCode: String { rawValue.uppercased() }

    /// Detects the best language from macOS preferred languages first, then falls back to OS region/country code.
    static var defaultForSystem: SharpLang {
        for pref in Locale.preferredLanguages {
            let code = pref.lowercased()
            if code.hasPrefix("cs") { return .cs }
            if code.hasPrefix("sk") { return .sk }
            if code.hasPrefix("de") { return .de }
            if code.hasPrefix("fr") { return .fr }
            if code.hasPrefix("es") { return .es }
            if code.hasPrefix("it") { return .it }
            if code.hasPrefix("pl") { return .pl }
            if code.hasPrefix("pt") { return .pt }
            if code.hasPrefix("nl") { return .nl }
            if code.hasPrefix("sv") { return .sv }
            if code.hasPrefix("tr") { return .tr }
            if code.hasPrefix("uk") { return .uk }
            if code.hasPrefix("ja") { return .ja }
            if code.hasPrefix("ko") { return .ko }
            if code.hasPrefix("zh") { return .zh }
            if code.hasPrefix("en") { return .en }
        }
        let region: String
        if #available(macOS 13.0, *) {
            region = (Locale.autoupdatingCurrent.region?.identifier ?? Locale.current.region?.identifier ?? "").uppercased()
        } else {
            region = (Locale.autoupdatingCurrent.regionCode ?? Locale.current.regionCode ?? "").uppercased()
        }
        switch region {
        case "CZ": return .cs
        case "SK": return .sk
        case "DE", "AT", "CH", "LI": return .de
        case "FR", "BE", "LU", "MC": return .fr
        case "ES", "MX", "AR", "CO", "CL", "PE": return .es
        case "IT", "SM", "VA": return .it
        case "PL": return .pl
        case "PT", "BR": return .pt
        case "NL": return .nl
        case "SE": return .sv
        case "TR": return .tr
        case "UA": return .uk
        case "JP": return .ja
        case "KR": return .ko
        case "CN", "TW", "HK", "MO": return .zh
        default: return .en
        }
    }
}

struct SharpL10n {
    let lang: SharpLang

    private func pick(_ map: [SharpLang: String]) -> String {
        map[lang] ?? map[.en] ?? ""
    }

    var studioTitle: String { "SharpScaler Studio" }

    var nativeLabel: String {
        pick([
            .en: "Native", .cs: "Nativní", .sk: "Natívne", .de: "Nativ", .fr: "Natif", .es: "Nativo",
            .it: "Nativo", .pl: "Natywna", .pt: "Nativo", .nl: "Natief", .sv: "Inbyggd", .tr: "Doğal",
            .uk: "Рідна", .ja: "ネイティブ", .ko: "네이티브", .zh: "原生"
        ])
    }

    var noDisplayDetected: String {
        pick([
            .en: "No Display Detected", .cs: "Žádný displej nenalezen", .sk: "Žiadny displej nenájdený",
            .de: "Kein Display erkannt", .fr: "Aucun écran détecté", .es: "No se detectó pantalla",
            .it: "Nessuno schermo rilevato", .pl: "Nie wykryto ekranu", .pt: "Nenhum monitor detectado",
            .nl: "Geen scherm gedetecteerd", .sv: "Ingen skärm hittad", .tr: "Ekran algılanmadı",
            .uk: "Дисплей не знайдено", .ja: "ディスプレイ未検出", .ko: "디스플레이 없음", .zh: "未检测到显示器"
        ])
    }

    var native2xHiDPI: String {
        pick([
            .en: "Native 2× HiDPI", .cs: "Nativní 2× HiDPI", .sk: "Natívne 2× HiDPI", .de: "Natives 2× HiDPI",
            .fr: "HiDPI 2× natif", .es: "HiDPI 2× nativo", .it: "HiDPI 2× nativo", .pl: "Natywne 2× HiDPI",
            .pt: "HiDPI 2× nativo", .nl: "Natief 2× HiDPI", .sv: "Inbyggd 2× HiDPI", .tr: "Doğal 2× HiDPI",
            .uk: "Рідний 2× HiDPI", .ja: "ネイティブ 2× HiDPI", .ko: "네이티브 2× HiDPI", .zh: "原生 2× HiDPI"
        ])
    }

    var direct1x: String {
        pick([
            .en: "1× Direct", .cs: "1× Přímé", .sk: "1× Priame", .de: "1× Direkt", .fr: "1× Direct",
            .es: "1× Directo", .it: "1× Diretto", .pl: "1× Bezpośrednio", .pt: "1× Direto", .nl: "1× Direct",
            .sv: "1× Direkt", .tr: "1× Doğrudan", .uk: "1× Прямий", .ja: "1× ダイレクト", .ko: "1× 다이렉트", .zh: "1× 直出"
        ])
    }

    var appOnly: String {
        pick([
            .en: "App-Only", .cs: "Jen appka", .sk: "Len appka", .de: "Nur App", .fr: "App seule",
            .es: "Solo app", .it: "Solo app", .pl: "Tylko app", .pt: "Só app", .nl: "Alleen app",
            .sv: "Endast app", .tr: "Sadece uyg.", .uk: "Лише додаток", .ja: "アプリのみ", .ko: "앱 전용", .zh: "仅应用"
        ])
    }

    var displayScalingTitle: String {
        pick([
            .en: "Display Scaling & Native HiDPI", .cs: "Škálování displeje a nativní HiDPI",
            .sk: "Škálovanie displeja a natívne HiDPI", .de: "Display-Skalierung & Natives HiDPI",
            .fr: "Mise à l'échelle & HiDPI natif", .es: "Escalado de pantalla y HiDPI nativo",
            .it: "Ridimensionamento & HiDPI nativo", .pl: "Skalowanie ekranu i natywne HiDPI",
            .pt: "Escala de tela e HiDPI nativo", .nl: "Schermschaal & Natief HiDPI",
            .sv: "Skärmskalning & Inbyggd HiDPI", .tr: "Ekran Ölçekleme & Doğal HiDPI",
            .uk: "Масштабування дисплея та HiDPI", .ja: "ディスプレイ設定とネイティブHiDPI",
            .ko: "디스플레이 스케일링 및 네이티브 HiDPI", .zh: "显示缩放与原生 HiDPI"
        ])
    }

    var nativePanelHeader: String {
        pick([
            .en: "NATIVE PANEL RESOLUTION (RENDER TARGET)", .cs: "NATIVNÍ ROZLIŠENÍ PANELU (CÍL VYKRESLOVÁNÍ)",
            .sk: "NATÍVNE ROZLÍŠENIE PANELU (CIEĽ)", .de: "NATIVE PANEL-AUFLÖSUNG (RENDER-ZIEL)",
            .fr: "RÉSOLUTION NATIVE DU PANNEAU", .es: "RESOLUCIÓN NATIVA DEL PANEL",
            .it: "RISOLUZIONE NATIVA DEL PANNELLO", .pl: "NATYWNA ROZDZIELCZOŚĆ PANELU",
            .pt: "RESOLUÇÃO NATIVA DO PAINEL", .nl: "NATIEVE PANEELRESOLUTIE",
            .sv: "INBYGGD PANELUPPLÖSNING", .tr: "DOĞAL PANEL ÇÖZÜNÜRLÜĞÜ",
            .uk: "РІДНА РОЗДІЛЬНІСТЬ ПАНЕЛІ", .ja: "ネイティブパネル解像度",
            .ko: "네이티브 패널 해상도", .zh: "原生面板分辨率（渲染目标）"
        ])
    }

    var activePanelPrefix: String {
        pick([
            .en: "Active Panel", .cs: "Aktivní panel", .sk: "Aktívny panel", .de: "Aktives Panel",
            .fr: "Panneau actif", .es: "Panel activo", .it: "Pannello attivo", .pl: "Aktywny panel",
            .pt: "Painel ativo", .nl: "Actief paneel", .sv: "Aktiv panel", .tr: "Aktif panel",
            .uk: "Активна панель", .ja: "使用中パネル", .ko: "활성 패널", .zh: "当前面板"
        ])
    }

    var targetUiHeader: String {
        pick([
            .en: "TARGET UI RESOLUTION (LARGER UI + CRISP 2× RETINA)",
            .cs: "CÍLOVÉ ROZLIŠENÍ UI (VĚTŠÍ UI + OSTRÉ 2× RETINA)",
            .sk: "CIEĽOVÉ ROZLÍŠENIE UI (VÄČŠIE UI + OSTRÉ 2× RETINA)",
            .de: "ZIEL-UI-AUFLÖSUNG (GRÖSSERES UI + SCHARFES 2× RETINA)",
            .fr: "RÉSOLUTION UI CIBLE (RETINA 2× NET)",
            .es: "RESOLUCIÓN UI OBJETIVO (RETINA 2× NÍTIDO)",
            .it: "RISOLUZIONE UI TARGET (RETINA 2× NITIDO)",
            .pl: "DOCELOWA ROZDZIELCZOŚĆ UI (OSTRE 2× RETINA)",
            .pt: "RESOLUÇÃO DE UI ALVO (RETINA 2× NÍTIDO)",
            .nl: "DOEL-UI-RESOLUTIE (SCHERP 2× RETINA)",
            .sv: "MÅLUPPLÖSNING FÖR UI (SKARP 2× RETINA)",
            .tr: "HEDEF ARAYÜZ ÇÖZÜNÜRLÜĞÜ (KESKİN 2× RETINA)",
            .uk: "ЦІЛЬОВА РОЗДІЛЬНІСТЬ UI (ЧІТКИЙ 2× RETINA)",
            .ja: "目標UI解像度（鮮明な2× Retina）",
            .ko: "목표 UI 해상도 (선명한 2× Retina)",
            .zh: "目标 UI 分辨率（清晰 2× Retina）"
        ])
    }

    var singlePassTag: String {
        pick([
            .en: "Single-pass iGPU · Zero mirroring", .cs: "Jednoprůchodové iGPU · Bez zrcadlení",
            .sk: "Jednopriechodové iGPU · Bez zrkadlenia", .de: "Single-Pass iGPU · Kein Mirroring",
            .fr: "iGPU mono-passe · Sans recopie", .es: "iGPU en un paso · Sin duplicación",
            .it: "iGPU singolo passaggio · Zero mirroring", .pl: "Jednoprzebiegowe iGPU · Bez mirroring",
            .pt: "iGPU passo único · Sem espelhamento", .nl: "Single-pass iGPU · Geen mirroring",
            .sv: "Enkelpass iGPU · Ingen spegling", .tr: "Tek geçişli iGPU · Yansıtmasız",
            .uk: "Однопрохідний iGPU · Без дублювання", .ja: "シングルパスiGPU・ミラーリングなし",
            .ko: "단일 패스 iGPU · 미러링 없음", .zh: "单通道 iGPU · 零镜像开销"
        ])
    }

    var hidpiActiveTitle: String {
        pick([
            .en: "Native 2× HiDPI Modes Active", .cs: "Nativní 2× HiDPI režimy aktivní",
            .sk: "Natívne 2× HiDPI režimy aktívne", .de: "Native 2× HiDPI-Modi aktiv",
            .fr: "Modes HiDPI 2× natifs actifs", .es: "Modos HiDPI 2× nativos activos",
            .it: "Modalità HiDPI 2× native attive", .pl: "Natywne tryby 2× HiDPI aktywne",
            .pt: "Modos HiDPI 2× nativos ativos", .nl: "Natieve 2× HiDPI-modi actief",
            .sv: "Inbyggda 2× HiDPI-lägen aktiva", .tr: "Doğal 2× HiDPI Modları Aktif",
            .uk: "Рідні режими 2× HiDPI активні", .ja: "ネイティブ2× HiDPIモード有効",
            .ko: "네이티브 2× HiDPI 모드 활성", .zh: "原生 2× HiDPI 模式已启用"
        ])
    }

    var hidpiRebootTitle: String {
        pick([
            .en: "Native HiDPI Profile Installed — Reboot Once",
            .cs: "Nativní HiDPI profil nainstalován — restartuj Mac",
            .sk: "Natívny HiDPI profil nainštalovaný — reštartuj Mac",
            .de: "HiDPI-Profil installiert — Einmal neu starten",
            .fr: "Profil HiDPI installé — Redémarrez une fois",
            .es: "Perfil HiDPI instalado — Reinicia una vez",
            .it: "Profilo HiDPI installato — Riavvia una volta",
            .pl: "Profil HiDPI zainstalowany — uruchom ponownie",
            .pt: "Perfil HiDPI instalado — Reinicie uma vez",
            .nl: "HiDPI-profiel geïnstalleerd — Herstart één keer",
            .sv: "HiDPI-profil installerad — Starta om en gång",
            .tr: "HiDPI Profili Kuruldu — Bir Kez Yeniden Başlatın",
            .uk: "Профіль HiDPI встановлено — перезавантажте Mac",
            .ja: "HiDPIプロファイル導入済み — 1回再起動してください",
            .ko: "HiDPI 프로필 설치됨 — 한 번 재시동하세요",
            .zh: "原生 HiDPI 配置已安装 — 请重启一次"
        ])
    }

    var hidpiUnlockTitle: String {
        pick([
            .en: "Unlock Native 2× HiDPI Modes (No Virtual Display)",
            .cs: "Odemknout nativní 2× HiDPI režimy (bez virtuálního displeje)",
            .sk: "Odomknúť natívne 2× HiDPI režimy (bez virtuálneho displeja)",
            .de: "Native 2× HiDPI-Modi freischalten (Ohne virtuelles Display)",
            .fr: "Débloquer les modes HiDPI 2× natifs (Sans écran virtuel)",
            .es: "Desbloquear modos HiDPI 2× nativos (Sin pantalla virtual)",
            .it: "Sblocca modalità HiDPI 2× native (Senza schermo virtuale)",
            .pl: "Odblokuj natywne tryby 2× HiDPI (Bez wirtualnego ekranu)",
            .pt: "Desbloquear modos HiDPI 2× nativos (Sem tela virtual)",
            .nl: "Ontgrendel natieve 2× HiDPI-modi (Zonder virtueel scherm)",
            .sv: "Lås upp inbyggda 2× HiDPI-lägen (Ingen virtuell skärm)",
            .tr: "Doğal 2× HiDPI Modlarını Aç (Sanal Ekran Yok)",
            .uk: "Розблокувати 2× HiDPI режими (Без віртуального дисплея)",
            .ja: "ネイティブ2× HiDPIモードを有効化（仮想ディスプレイ不要）",
            .ko: "네이티브 2× HiDPI 모드 잠금 해제 (가상 디스플레이 없음)",
            .zh: "解锁原生 2× HiDPI 模式（无需虚拟显示器）"
        ])
    }

    func hidpiOverrideDesc(_ tag: String) -> String {
        switch lang {
        case .cs: return "Zapíše nativní Apple scale-resolutions pro \(tag) — nulová režie zrcadlení, ideální pro Intel iGPU."
        case .sk: return "Zapíše natívne Apple scale-resolutions pre \(tag) — nulová réžia zrkadlenia, ideálne pre Intel iGPU."
        case .de: return "Schreibt native Apple scale-resolutions für \(tag) — kein Mirroring-Overhead, optimal für Intel iGPU."
        case .fr: return "Écrit les scale-resolutions Apple natives pour \(tag) — zéro surcoût de recopie, idéal pour Intel iGPU."
        case .es: return "Escribe scale-resolutions nativas de Apple para \(tag) — sin sobrecarga, óptimo para Intel iGPU."
        case .it: return "Scrive scale-resolutions native Apple per \(tag) — zero overhead mirroring, ideale per Intel iGPU."
        case .pl: return "Zapisuje natywne scale-resolutions Apple dla \(tag) — zerowy narzut, optymalne dla Intel iGPU."
        case .pt: return "Grava scale-resolutions nativas da Apple para \(tag) — zero sobrecarga, ideal para Intel iGPU."
        case .nl: return "Schrijft Apple-natieve scale-resolutions voor \(tag) — geen mirroring-overhead, optimaal voor Intel iGPU."
        case .sv: return "Skriver Apple-inbyggda scale-resolutions för \(tag) — ingen spegling, optimalt för Intel iGPU."
        case .tr: return "\(tag) için yerel Apple scale-resolutions yazar — sıfır yansıtma yükü, Intel iGPU için ideal."
        case .uk: return "Записує рідні scale-resolutions Apple для \(tag) — нульове навантаження, ідеально для Intel iGPU."
        case .ja: return "\(tag) 向けにAppleネイティブ scale-resolutions を書き込みます — ミラーリング負荷ゼロ。"
        case .ko: return "\(tag)에 Apple 네이티브 scale-resolutions를 기록합니다 — 미러링 부하 0, Intel iGPU 최적화."
        case .zh: return "为 \(tag) 写入 Apple 原生 scale-resolutions — 零镜像开销，专为 Intel iGPU 优化。"
        case .en: return "Writes Apple-native scale-resolutions for \(tag) — zero mirroring overhead, optimal for Intel iGPU."
        }
    }

    var restoreBtn: String {
        pick([
            .en: "Restore", .cs: "Obnovit", .sk: "Obnoviť", .de: "Wiederherstellen", .fr: "Restaurer",
            .es: "Restaurar", .it: "Ripristina", .pl: "Przywróć", .pt: "Restaurar", .nl: "Herstel",
            .sv: "Återställ", .tr: "Geri Yükle", .uk: "Відновити", .ja: "復元", .ko: "복원", .zh: "恢复"
        ])
    }

    var updateHiDPIBtn: String {
        pick([
            .en: "Update HiDPI", .cs: "Aktualizovat HiDPI", .sk: "Aktualizovať HiDPI", .de: "HiDPI aktualisieren",
            .fr: "Mettre à jour HiDPI", .es: "Actualizar HiDPI", .it: "Aggiorna HiDPI", .pl: "Aktualizuj HiDPI",
            .pt: "Atualizar HiDPI", .nl: "HiDPI bijwerken", .sv: "Uppdatera HiDPI", .tr: "HiDPI Güncelle",
            .uk: "Оновити HiDPI", .ja: "HiDPIを更新", .ko: "HiDPI 업데이트", .zh: "更新 HiDPI"
        ])
    }

    var installHiDPIBtn: String {
        pick([
            .en: "Install HiDPI", .cs: "Instalovat HiDPI", .sk: "Inštalovať HiDPI", .de: "HiDPI installieren",
            .fr: "Installer HiDPI", .es: "Instalar HiDPI", .it: "Installa HiDPI", .pl: "Zainstaluj HiDPI",
            .pt: "Instalar HiDPI", .nl: "HiDPI installeren", .sv: "Installera HiDPI", .tr: "HiDPI Kur",
            .uk: "Встановити HiDPI", .ja: "HiDPIを導入", .ko: "HiDPI 설치", .zh: "安装 HiDPI"
        ])
    }

    var pipeScalerTitle: String {
        pick([
            .en: "Hardware Intel Pipe Scaler (PS_CTRL)", .cs: "Hardwarový Intel Pipe Scaler (PS_CTRL)",
            .sk: "Hardvérový Intel Pipe Scaler (PS_CTRL)", .de: "Hardware Intel Pipe Scaler (PS_CTRL)",
            .fr: "Intel Pipe Scaler matériel (PS_CTRL)", .es: "Intel Pipe Scaler por hardware (PS_CTRL)",
            .it: "Intel Pipe Scaler hardware (PS_CTRL)", .pl: "Sprzętowy Intel Pipe Scaler (PS_CTRL)",
            .pt: "Intel Pipe Scaler por hardware (PS_CTRL)", .nl: "Hardware Intel Pipe Scaler (PS_CTRL)",
            .sv: "Hårdvaru-Intel Pipe Scaler (PS_CTRL)", .tr: "Donanım Intel Pipe Scaler (PS_CTRL)",
            .uk: "Апаратний Intel Pipe Scaler (PS_CTRL)", .ja: "ハードウェア Intel Pipe Scaler (PS_CTRL)",
            .ko: "하드웨어 Intel Pipe Scaler (PS_CTRL)", .zh: "硬件 Intel Pipe Scaler (PS_CTRL)"
        ])
    }

    var kextConnectedSub: String {
        pick([
            .en: "Live MMIO via Lilu Kext", .cs: "Živé MMIO přes Lilu Kext", .sk: "Živé MMIO cez Lilu Kext",
            .de: "Live-MMIO über Lilu Kext", .fr: "MMIO en direct via Lilu Kext", .es: "MMIO en vivo vía Lilu Kext",
            .it: "MMIO live tramite Lilu Kext", .pl: "MMIO na żywo przez Lilu Kext", .pt: "MMIO ao vivo via Lilu Kext",
            .nl: "Live MMIO via Lilu Kext", .sv: "Live MMIO via Lilu Kext", .tr: "Lilu Kext ile Canlı MMIO",
            .uk: "Живий MMIO через Lilu Kext", .ja: "Lilu Kext経由ライブMMIO", .ko: "Lilu Kext 실시간 MMIO", .zh: "通过 Lilu Kext 实时 MMIO"
        ])
    }

    var kextOptionalSub: String {
        pick([
            .en: "Optional — Install SharpScaler.kext", .cs: "Volitelné — nainstaluj SharpScaler.kext",
            .sk: "Voliteľné — nainštaluj SharpScaler.kext", .de: "Optional — SharpScaler.kext installieren",
            .fr: "Optionnel — Installer SharpScaler.kext", .es: "Opcional — Instalar SharpScaler.kext",
            .it: "Opzionale — Installa SharpScaler.kext", .pl: "Opcjonalnie — zainstaluj SharpScaler.kext",
            .pt: "Opcional — Instalar SharpScaler.kext", .nl: "Optioneel — Installeer SharpScaler.kext",
            .sv: "Valfritt — Installera SharpScaler.kext", .tr: "İsteğe bağlı — SharpScaler.kext kur",
            .uk: "Опційно — встановіть SharpScaler.kext", .ja: "任意 — SharpScaler.kext を導入",
            .ko: "선택 사항 — SharpScaler.kext 설치", .zh: "可选 — 安装 SharpScaler.kext"
        ])
    }

    var filterKernelHeader: String {
        pick([
            .en: "SCALER FILTER KERNEL (1× MODES)", .cs: "FILTR ŠKÁLOVÁNÍ (1× REŽIMY)",
            .sk: "FILTER ŠKÁLOVANIA (1× REŽIMY)", .de: "SCALER-FILTERKERNEL (1× MODI)",
            .fr: "NOYAU DE FILTRE SCALER (MODES 1×)", .es: "FILTRO DE ESCALADO (MODOS 1×)",
            .it: "FILTRO SCALER (MODALITÀ 1×)", .pl: "FILTR SKALERA (TRYBY 1×)",
            .pt: "FILTRO DO SCALER (MODOS 1×)", .nl: "SCALER-FILTERKERNEL (1× MODI)",
            .sv: "SCALER-FILTERKÄRNA (1× LÄGEN)", .tr: "ÖLÇEKLEME FİLTRE ÇEKİRDEĞİ (1×)",
            .uk: "ФІЛЬТР МАСШТАБУВАННЯ (1× РЕЖИМИ)", .ja: "スケーラーフィルター（1×モード）",
            .ko: "스케일러 필터 커널 (1× 모드)", .zh: "缩放滤波核（1× 模式）"
        ])
    }

    var geometryHeader: String {
        pick([
            .en: "OUTPUT GEOMETRY (PS_WIN_SZ)", .cs: "VÝSTUPNÍ GEOMETRIE (PS_WIN_SZ)",
            .sk: "VÝSTUPNÁ GEOMETRIA (PS_WIN_SZ)", .de: "AUSGABEGEOMETRIE (PS_WIN_SZ)",
            .fr: "GÉOMÉTRIE DE SORTIE (PS_WIN_SZ)", .es: "GEOMETRÍA DE SALIDA (PS_WIN_SZ)",
            .it: "GEOMETRIA DI USCITA (PS_WIN_SZ)", .pl: "GEOMETRIA WYJŚCIA (PS_WIN_SZ)",
            .pt: "GEOMETRIA DE SAÍDA (PS_WIN_SZ)", .nl: "UITVOERGEOMETRIE (PS_WIN_SZ)",
            .sv: "UTDATA-GEOMETRI (PS_WIN_SZ)", .tr: "ÇIKIŞ GEOMETRİSİ (PS_WIN_SZ)",
            .uk: "ГЕОМЕТРІЯ ВИВОДУ (PS_WIN_SZ)", .ja: "出力ジオメトリ (PS_WIN_SZ)",
            .ko: "출력 지오메트리 (PS_WIN_SZ)", .zh: "输出几何 (PS_WIN_SZ)"
        ])
    }

    var textSmoothingHeader: String {
        pick([
            .en: "TEXT SMOOTHING", .cs: "VYHLAZOVÁNÍ PÍSMA", .sk: "VYHLADZOVANIE PÍSMA",
            .de: "SCHRIFTGLÄTTUNG", .fr: "LISSAGE DU TEXTE", .es: "SUAVIZADO DE TEXTO",
            .it: "SMOOTHING TESTO", .pl: "WYGŁADZANIE CZCIONEK", .pt: "SUAVIZAÇÃO DE TEXTO",
            .nl: "TEKSTGLADHEID", .sv: "TEXTUTJÄMNING", .tr: "METİN YUMUŞATMA",
            .uk: "ЗГЛАДЖУВАННЯ ШРИФТІВ", .ja: "フォントスムージング", .ko: "텍스트 다듬기", .zh: "字体平滑"
        ])
    }

    var fullscreenLabel: String {
        pick([
            .en: "Fullscreen", .cs: "Celá obr.", .sk: "Celá obr.", .de: "Vollbild", .fr: "Plein écran",
            .es: "Completa", .it: "Intero", .pl: "Pełny", .pt: "Cheia", .nl: "Volledig",
            .sv: "Helskärm", .tr: "Tam ekran", .uk: "На весь екр.", .ja: "全画面", .ko: "전체 화면", .zh: "全屏"
        ])
    }

    var smoothOff: String {
        pick([
            .en: "Off", .cs: "Vyp.", .sk: "Vyp.", .de: "Aus", .fr: "Non", .es: "No", .it: "Off",
            .pl: "Wył.", .pt: "Não", .nl: "Uit", .sv: "Av", .tr: "Kapalı", .uk: "Вимк.", .ja: "オフ", .ko: "끔", .zh: "关"
        ])
    }

    var smoothLight: String {
        pick([
            .en: "Light", .cs: "Jemné", .sk: "Jemné", .de: "Leicht", .fr: "Léger", .es: "Suave", .it: "Leggero",
            .pl: "Lekkie", .pt: "Leve", .nl: "Licht", .sv: "Lätt", .tr: "Hafif", .uk: "Легке", .ja: "弱", .ko: "약하게", .zh: "轻"
        ])
    }

    var smoothMed: String {
        pick([
            .en: "Med", .cs: "Střed.", .sk: "Stred.", .de: "Mittel", .fr: "Moyen", .es: "Medio", .it: "Medio",
            .pl: "Śred.", .pt: "Médio", .nl: "Gem.", .sv: "Medel", .tr: "Orta", .uk: "Серед.", .ja: "中", .ko: "중간", .zh: "中"
        ])
    }

    var smoothStrong: String {
        pick([
            .en: "Strong", .cs: "Silné", .sk: "Silné", .de: "Stark", .fr: "Fort", .es: "Fuerte", .it: "Forte",
            .pl: "Silne", .pt: "Forte", .nl: "Sterk", .sv: "Stark", .tr: "Güçlü", .uk: "Сильне", .ja: "強", .ko: "강하게", .zh: "强"
        ])
    }

    var smartBoostTitle: String {
        pick([
            .en: "Smart Retina Sharpness Boost", .cs: "Chytré doostření Retina (Smart Boost)",
            .sk: "Chytré doostrenie Retina (Smart Boost)", .de: "Smart Retina Schärfe-Boost",
            .fr: "Boost de netteté Retina intelligent", .es: "Mejora inteligente de nitidez Retina",
            .it: "Boost nitidezza Retina intelligente", .pl: "Inteligentne wyostrzanie Retina",
            .pt: "Aumento inteligente de nitidez Retina", .nl: "Slimme Retina-scherpteboost",
            .sv: "Smart Retina-skärpeförstärkning", .tr: "Akıllı Retina Keskinlik Artışı",
            .uk: "Розумне підсилення чіткості Retina", .ja: "スマート Retina シャープネスブースト",
            .ko: "스마트 Retina 선명도 부스트", .zh: "智能 Retina 锐度增强"
        ])
    }

    var smartBoostDesc: String {
        pick([
            .en: "Auto-applies Intel HQ 7×5 + Edge Enhance (0x91000000) & AppleFontSmoothing=0 on 2× HiDPI.",
            .cs: "Automaticky použije Intel HQ 7×5 + Edge Enhance a AppleFontSmoothing=0 v 2× HiDPI.",
            .sk: "Automaticky použije Intel HQ 7×5 + Edge Enhance a AppleFontSmoothing=0 v 2× HiDPI.",
            .de: "Wendet Intel HQ 7×5 + Edge Enhance & AppleFontSmoothing=0 bei 2× HiDPI automatisch an.",
            .fr: "Applique Intel HQ 7×5 + Edge Enhance et AppleFontSmoothing=0 automatiquement en HiDPI 2×.",
            .es: "Aplica Intel HQ 7×5 + Edge Enhance y AppleFontSmoothing=0 automáticamente en HiDPI 2×.",
            .it: "Applica automaticamente Intel HQ 7×5 + Edge Enhance e AppleFontSmoothing=0 in HiDPI 2×.",
            .pl: "Automatycznie stosuje Intel HQ 7×5 + Edge Enhance i AppleFontSmoothing=0 w 2× HiDPI.",
            .pt: "Aplica automaticamente Intel HQ 7×5 + Edge Enhance e AppleFontSmoothing=0 em HiDPI 2×.",
            .nl: "Past automatisch Intel HQ 7×5 + Edge Enhance & AppleFontSmoothing=0 toe op 2× HiDPI.",
            .sv: "Tillämpar Intel HQ 7×5 + Edge Enhance & AppleFontSmoothing=0 automatiskt i 2× HiDPI.",
            .tr: "2× HiDPI'da Intel HQ 7×5 + Edge Enhance ve AppleFontSmoothing=0 otomatik uygulanır.",
            .uk: "Автоматично застосовує Intel HQ 7×5 + Edge Enhance та AppleFontSmoothing=0 у 2× HiDPI.",
            .ja: "2× HiDPI時に Intel HQ 7×5 + Edge Enhance と AppleFontSmoothing=0 を自動適用。",
            .ko: "2× HiDPI에서 Intel HQ 7×5 + Edge Enhance 및 AppleFontSmoothing=0 자동 적용.",
            .zh: "在 2× HiDPI 下自动应用 Intel HQ 7×5 + 边缘增强与 AppleFontSmoothing=0。"
        ])
    }

    var launchAtLoginTitle: String {
        pick([
            .en: "Start Silently in Menu Bar at Login", .cs: "Spustit tiše v liště po přihlášení",
            .sk: "Spustiť potichu v lište po prihlásení", .de: "Beim Anmelden still in Menüleiste starten",
            .fr: "Démarrer discrètement dans la barre des menus", .es: "Iniciar en silencio en la barra de menús",
            .it: "Avvia silenziosamente nella barra dei menu", .pl: "Uruchom cicho na pasku menu przy logowaniu",
            .pt: "Iniciar silenciosamente na barra de menus", .nl: "Stil starten in menubalk bij inloggen",
            .sv: "Starta tyst i menyraden vid inloggning", .tr: "Girişte Menü Çubuğunda Sessizce Başlat",
            .uk: "Тихий запуск у рядку меню під час входу", .ja: "ログイン時にメニューバーで静かに起動",
            .ko: "로그인 시 메뉴 막대에서 조용히 시작", .zh: "登录时在菜单栏静默启动"
        ])
    }

    var launchAtLoginDesc: String {
        pick([
            .en: "Applies saved Intel Pipe Scaler profile automatically without Dock icon.",
            .cs: "Automaticky aplikuje uložený profil Intel Pipe Scaler bez ikony v Docku.",
            .sk: "Automaticky aplikuje uložený profil Intel Pipe Scaler bez ikony v Docku.",
            .de: "Wendet das gespeicherte Intel Pipe Scaler-Profil automatisch ohne Dock-Symbol an.",
            .fr: "Applique le profil Intel Pipe Scaler enregistré sans icône dans le Dock.",
            .es: "Aplica el perfil Intel Pipe Scaler guardado sin icono en el Dock.",
            .it: "Applica il profilo Intel Pipe Scaler salvato senza icona nel Dock.",
            .pl: "Automatycznie stosuje zapisany profil Intel Pipe Scaler bez ikony w Docku.",
            .pt: "Aplica o perfil Intel Pipe Scaler salvo automaticamente sem ícone no Dock.",
            .nl: "Past het opgeslagen Intel Pipe Scaler-profiel automatisch toe zonder Dock-icoon.",
            .sv: "Tillämpar sparad Intel Pipe Scaler-profil automatiskt utan Dock-ikon.",
            .tr: "Dock simgesi olmadan kayıtlı Intel Pipe Scaler profilini otomatik uygular.",
            .uk: "Автоматично застосовує збережений профіль Intel Pipe Scaler без іконки в Dock.",
            .ja: "Dockアイコンなしで保存済みの Intel Pipe Scaler プロファイルを自動適用。",
            .ko: "Dock 아이콘 없이 저장된 Intel Pipe Scaler 프로필을 자동 적용합니다.",
            .zh: "自动应用已保存的 Intel Pipe Scaler 配置，不显示 Dock 图标。"
        ])
    }

    var targetUiResPopover: String {
        pick([
            .en: "Target UI Resolution", .cs: "Cílové rozlišení UI", .sk: "Cieľové rozlíšenie UI",
            .de: "Ziel-UI-Auflösung", .fr: "Résolution UI cible", .es: "Resolución UI objetivo",
            .it: "Risoluzione UI target", .pl: "Docelowa rozdzielczość UI", .pt: "Resolução de UI alvo",
            .nl: "Doel-UI-resolutie", .sv: "Målupplösning för UI", .tr: "Hedef Arayüz Çözünürlüğü",
            .uk: "Цільова роздільність UI", .ja: "目標UI解像度", .ko: "목표 UI 해상도", .zh: "目标 UI 分辨率"
        ])
    }

    var uiSizeLabel: String {
        pick([
            .en: "UI Size", .cs: "Velikost UI", .sk: "Veľkosť UI", .de: "UI-Größe", .fr: "Taille UI",
            .es: "Tamaño UI", .it: "Dim. UI", .pl: "Rozmiar UI", .pt: "Tam. UI", .nl: "UI-grootte",
            .sv: "UI-storlek", .tr: "UI Boyutu", .uk: "Розмір UI", .ja: "UIサイズ", .ko: "UI 크기", .zh: "UI 尺寸"
        ])
    }

    var rebootToEnable2x: String {
        pick([
            .en: "Reboot to enable 2×", .cs: "Restartuj pro 2×", .sk: "Reštartuj pre 2×",
            .de: "Neustart für 2×", .fr: "Redémarrer pour 2×", .es: "Reinicia para 2×",
            .it: "Riavvia per 2×", .pl: "Restart dla 2×", .pt: "Reinicie p/ 2×", .nl: "Herstart voor 2×",
            .sv: "Starta om för 2×", .tr: "2× için yeniden başlat", .uk: "Перезавантажте для 2×",
            .ja: "再起動で2×有効", .ko: "2× 활성화를 위해 재시동", .zh: "重启以启用 2×"
        ])
    }

    var hidpiNotInstalled: String {
        pick([
            .en: "HiDPI not installed", .cs: "HiDPI nenainstalováno", .sk: "HiDPI nenainštalované",
            .de: "HiDPI nicht installiert", .fr: "HiDPI non installé", .es: "HiDPI no instalado",
            .it: "HiDPI non installato", .pl: "HiDPI niezainstalowane", .pt: "HiDPI não instalado",
            .nl: "HiDPI niet geïnstalleerd", .sv: "HiDPI ej installerat", .tr: "HiDPI kurulu değil",
            .uk: "HiDPI не встановлено", .ja: "HiDPI未導入", .ko: "HiDPI 미설치", .zh: "未安装 HiDPI"
        ])
    }

    var native2xReady: String {
        pick([
            .en: "Native 2× Ready", .cs: "Nativní 2× připraveno", .sk: "Natívne 2× pripravené",
            .de: "Natives 2× bereit", .fr: "2× natif prêt", .es: "2× nativo listo",
            .it: "2× nativo pronto", .pl: "Natywne 2× gotowe", .pt: "2× nativo pronto",
            .nl: "Natief 2× gereed", .sv: "Inbyggd 2× redo", .tr: "Doğal 2× Hazır",
            .uk: "Рідний 2× готовий", .ja: "ネイティブ2×準備完了", .ko: "네이티브 2× 준비됨", .zh: "原生 2× 就绪"
        ])
    }

    var installingProfile: String {
        pick([
            .en: "Installing Profile…", .cs: "Instaluji profil…", .sk: "Inštalujem profil…",
            .de: "Installiere Profil…", .fr: "Installation du profil…", .es: "Instalando perfil…",
            .it: "Installazione profilo…", .pl: "Instalowanie profilu…", .pt: "Instalando perfil…",
            .nl: "Profiel installeren…", .sv: "Installerar profil…", .tr: "Profil kuruluyor…",
            .uk: "Встановлення профілю…", .ja: "プロファイルを導入中…", .ko: "프로필 설치 중…", .zh: "正在安装配置…"
        ])
    }

    var installNativeHiDPIProfile: String {
        pick([
            .en: "Install Native HiDPI Profile", .cs: "Nainstalovat nativní HiDPI profil",
            .sk: "Nainštalovať natívny HiDPI profil", .de: "Natives HiDPI-Profil installieren",
            .fr: "Installer le profil HiDPI natif", .es: "Instalar perfil HiDPI nativo",
            .it: "Installa profilo HiDPI nativo", .pl: "Zainstaluj natywny profil HiDPI",
            .pt: "Instalar perfil HiDPI nativo", .nl: "Natief HiDPI-profiel installeren",
            .sv: "Installera inbyggd HiDPI-profil", .tr: "Doğal HiDPI Profilini Kur",
            .uk: "Встановити рідний HiDPI-профіль", .ja: "ネイティブHiDPIプロファイルを導入",
            .ko: "네이티브 HiDPI 프로필 설치", .zh: "安装原生 HiDPI 配置"
        ])
    }

    var openStudio: String {
        pick([
            .en: "Open Studio", .cs: "Otevřít Studio", .sk: "Otvoriť Studio", .de: "Studio öffnen",
            .fr: "Ouvrir Studio", .es: "Abrir Studio", .it: "Apri Studio", .pl: "Otwórz Studio",
            .pt: "Abrir Studio", .nl: "Open Studio", .sv: "Öppna Studio", .tr: "Studio'yu Aç",
            .uk: "Відкрити Studio", .ja: "Studioを開く", .ko: "Studio 열기", .zh: "打开 Studio"
        ])
    }

    var refreshTooltip: String {
        pick([
            .en: "Refresh Display & Kext State", .cs: "Obnovit stav displeje a kextu",
            .sk: "Obnoviť stav displeja a kextu", .de: "Display- & Kext-Status aktualisieren",
            .fr: "Actualiser l'état de l'écran et du kext", .es: "Actualizar estado de pantalla y kext",
            .it: "Aggiorna stato schermo e kext", .pl: "Odśwież stan ekranu i kextu",
            .pt: "Atualizar estado do monitor e kext", .nl: "Scherm- en kext-status vernieuwen",
            .sv: "Uppdatera skärm- och kext-status", .tr: "Ekran ve Kext Durumunu Yenile",
            .uk: "Оновити стан дисплея та kext", .ja: "ディスプレイとKext状態を更新",
            .ko: "디스플레이 및 Kext 상태 새로고침", .zh: "刷新显示器与 Kext 状态"
        ])
    }

    var quitTooltip: String {
        pick([
            .en: "Quit SharpScaler", .cs: "Ukončit SharpScaler", .sk: "Ukončiť SharpScaler",
            .de: "SharpScaler beenden", .fr: "Quitter SharpScaler", .es: "Salir de SharpScaler",
            .it: "Esci da SharpScaler", .pl: "Zakończ SharpScaler", .pt: "Sair do SharpScaler",
            .nl: "Stop SharpScaler", .sv: "Avsluta SharpScaler", .tr: "SharpScaler'dan Çık",
            .uk: "Вийти з SharpScaler", .ja: "SharpScalerを終了", .ko: "SharpScaler 종료", .zh: "退出 SharpScaler"
        ])
    }

    var defaultHint: String {
        pick([
            .en: "Select a HW Pipe 2× mode for 0% GPU downscale + hardware HQ Edge Enhance.",
            .cs: "Vyber režim HW Pipe 2× pro 0% GPU downscale a hardwarové HQ doostření.",
            .sk: "Vyber režim HW Pipe 2× pre 0% GPU downscale a hardvérové HQ doostrenie.",
            .de: "Wähle HW Pipe 2× für 0% GPU-Downscale + Hardware HQ Edge Enhance.",
            .fr: "Choisissez un mode HW Pipe 2× pour 0% de coût GPU + HQ Edge Enhance matériel.",
            .es: "Elige un modo HW Pipe 2× para 0% de carga GPU + HQ Edge Enhance por hardware.",
            .it: "Scegli una modalità HW Pipe 2× per 0% GPU downscale + HQ Edge Enhance hardware.",
            .pl: "Wybierz tryb HW Pipe 2× dla 0% obciążenia GPU i sprzętowego HQ Edge Enhance.",
            .pt: "Selecione um modo HW Pipe 2× para 0% de custo GPU + HQ Edge Enhance em hardware.",
            .nl: "Kies een HW Pipe 2×-modus voor 0% GPU-downscale + hardware HQ Edge Enhance.",
            .sv: "Välj ett HW Pipe 2×-läge för 0% GPU-nedskalning + hårdvaru-HQ Edge Enhance.",
            .tr: "0% GPU yükü ve donanım HQ Edge Enhance için bir HW Pipe 2× modu seçin.",
            .uk: "Виберіть режим HW Pipe 2× для 0% навантаження GPU + апаратного HQ Edge Enhance.",
            .ja: "GPU負荷0%＋ハードウェアHQエッジ強調のためHW Pipe 2×モードを選択してください。",
            .ko: "0% GPU 다운스케일과 하드웨어 HQ Edge Enhance를 위해 HW Pipe 2× 모드를 선택하세요.",
            .zh: "选择 HW Pipe 2× 模式以实现 0% GPU 缩放开销与硬件 HQ 边缘增强。"
        ])
    }

    var zeroScalingCost: String {
        pick([
            .en: "Zero scaling cost", .cs: "Nulová režie škálování", .sk: "Nulová réžia škálovania",
            .de: "Keine Skalierungskosten", .fr: "Coût de mise à l'échelle nul", .es: "Sin coste de escalado",
            .it: "Zero costo scaling", .pl: "Zerowy koszt skalowania", .pt: "Custo zero de escala",
            .nl: "Geen schaalkosten", .sv: "Noll skalningskostnad", .tr: "Sıfır ölçekleme yükü",
            .uk: "Нульове навантаження", .ja: "スケーリング負荷ゼロ", .ko: "스케일링 비용 0", .zh: "零缩放开销"
        ])
    }
}
