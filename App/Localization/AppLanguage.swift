import Foundation

/// 앱 화면 언어 (자막 언어와는 별개).
/// 번역 표는 코드 안에 들어 있어 인터넷 없이 동작하며, 앱 안에서 바로 바꿀 수 있습니다.
/// 원문(한국어)을 열쇠로 쓰므로 새 문구를 추가할 때는 아래 표에도 같은 열쇠로 넣어 주세요.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, ko, en, ja
    case zhHans = "zh-Hans"
    case es, fr

    var id: String { rawValue }
    static let storageKey = "appLanguage"

    /// 각 언어 이름은 그 언어 자체로 표시 (사용자가 못 읽는 언어로 바뀌어도 되돌릴 수 있게)
    var displayName: String {
        switch self {
        case .system: return L("기기 설정 따르기")
        case .ko: return "한국어"
        case .en: return "English"
        case .ja: return "日本語"
        case .zhHans: return "简体中文"
        case .es: return "Español"
        case .fr: return "Français"
        }
    }

    static var selected: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .system
    }

    /// 실제로 화면에 쓸 언어 코드 ("기기 설정 따르기"면 기기 언어 중 지원하는 첫 번째, 없으면 영어)
    static var effectiveCode: String {
        let chosen = selected
        if chosen != .system { return chosen.rawValue }
        for preferred in Locale.preferredLanguages {
            let lower = preferred.lowercased()
            if lower.hasPrefix("zh") { return AppLanguage.zhHans.rawValue }
            for language in [AppLanguage.ko, .en, .ja, .es, .fr] where lower.hasPrefix(language.rawValue) {
                return language.rawValue
            }
        }
        return AppLanguage.en.rawValue
    }
}

/// 언어 이름을 현재 앱 언어로 표시 (예: 앱이 한국어면 "ja-JP" → "일본어(일본)"). iOS 내장 이름표 사용.
enum LanguageNames {
    static func display(_ identifier: String) -> String {
        let locale = Locale(identifier: AppLanguage.effectiveCode)
        guard let name = locale.localizedString(forIdentifier: identifier), let first = name.first else { return identifier }
        return String(first).uppercased(with: locale) + name.dropFirst()
    }
}

/// 화면 문구를 현재 앱 언어로 바꿉니다. 인자가 있으면 String(format:)으로 채웁니다.
func L(_ korean: String, _ arguments: CVarArg...) -> String {
    let code = AppLanguage.effectiveCode
    let text = code == AppLanguage.ko.rawValue ? korean : (AppStrings.table[korean]?[code] ?? AppStrings.table[korean]?["en"] ?? korean)
    return arguments.isEmpty ? text : String(format: text, arguments: arguments)
}

private enum AppStrings {
    static let table: [String: [String: String]] = [
        "%.1f / %.1f초": ["en": "%.1f / %.1fs", "ja": "%.1f / %.1f秒", "zh-Hans": "%.1f / %.1f秒", "es": "%.1f / %.1f s", "fr": "%.1f / %.1f s"],
        "%.1f초": ["en": "%.1fs", "ja": "%.1f秒", "zh-Hans": "%.1f秒", "es": "%.1f s", "fr": "%.1f s"],
        "%.1f초 (16 kHz mono)": ["en": "%.1fs (16 kHz mono)", "ja": "%.1f秒（16 kHz モノラル）", "zh-Hans": "%.1f秒（16 kHz 单声道）", "es": "%.1f s (16 kHz mono)", "fr": "%.1f s (16 kHz mono)"],
        "%.1f초 수신": ["en": "%.1fs received", "ja": "%.1f秒 受信", "zh-Hans": "已接收 %.1f秒", "es": "%.1f s recibidos", "fr": "%.1f s reçues"],
        "%.2f초": ["en": "%.2fs", "ja": "%.2f秒", "zh-Hans": "%.2f秒", "es": "%.2f s", "fr": "%.2f s"],
        "%@ 모델을 받지 못했어요: %@": ["en": "Couldn't download the %@ model: %@", "ja": "%@ のモデルをダウンロードできませんでした: %@", "zh-Hans": "无法下载%@模型：%@", "es": "No se pudo descargar el modelo de %@: %@", "fr": "Impossible de télécharger le modèle %@ : %@"],
        "%@ 인식 모델 다운로드 중… (처음 한 번)": ["en": "Downloading %@ speech model… (first time only)", "ja": "%@ の音声モデルをダウンロード中…（初回のみ）", "zh-Hans": "正在下载%@语音模型…（仅首次）", "es": "Descargando modelo de voz de %@… (solo la primera vez)", "fr": "Téléchargement du modèle vocal %@… (première fois uniquement)"],
        "%@ 인식 중": ["en": "Recognizing %@", "ja": "%@ を認識中", "zh-Hans": "正在识别%@", "es": "Reconociendo %@", "fr": "Reconnaissance : %@"],
        "%@ 인식 중 (%ld Hz 입력)": ["en": "Recognizing %@ (%ld Hz input)", "ja": "%@ を認識中（%ld Hz 入力）", "zh-Hans": "正在识别%@（%ld Hz 输入）", "es": "Reconociendo %@ (entrada %ld Hz)", "fr": "Reconnaissance : %@ (entrée %ld Hz)"],
        "%@는 이 기기의 SpeechTranscriber에서 지원되지 않습니다": ["en": "%@ is not supported by SpeechTranscriber on this device", "ja": "%@ はこのデバイスの SpeechTranscriber では対応していません", "zh-Hans": "此设备的 SpeechTranscriber 不支持%@", "es": "%@ no es compatible con SpeechTranscriber en este dispositivo", "fr": "%@ n'est pas pris en charge par SpeechTranscriber sur cet appareil"],
        "%d회 / %.2f초": ["en": "%d times / %.2fs", "ja": "%d回 / %.2f秒", "zh-Hans": "%d次 / %.2f秒", "es": "%d veces / %.2f s", "fr": "%d fois / %.2f s"],
        "%ld개": ["en": "%ld", "ja": "%ld件", "zh-Hans": "%ld条", "es": "%ld", "fr": "%ld"],
        "%ld회": ["en": "%ld times", "ja": "%ld回", "zh-Hans": "%ld次", "es": "%ld veces", "fr": "%ld fois"],
        "AI로 다듬은 문장": ["en": "Sentences polished by AI", "ja": "AIで整えた文", "zh-Hans": "AI 润色的句子", "es": "Frases pulidas por IA", "fr": "Phrases améliorées par l'IA"],
        "AI로 번역 다듬기 (실험)": ["en": "Polish translations with AI (beta)", "ja": "AIで翻訳を整える（試験的）", "zh-Hans": "用 AI 润色翻译（实验）", "es": "Pulir traducciones con IA (beta)", "fr": "Améliorer les traductions avec l'IA (bêta)"],
        "PiP 시작 실패: %@": ["en": "Couldn't start PiP: %@", "ja": "PiPを開始できません: %@", "zh-Hans": "无法启动画中画：%@", "es": "No se pudo iniciar PiP: %@", "fr": "Impossible de lancer le PiP : %@"],
        "ReplayKit 확장": ["en": "ReplayKit extension", "ja": "ReplayKit 拡張", "zh-Hans": "ReplayKit 扩展", "es": "Extensión ReplayKit", "fr": "Extension ReplayKit"],
        "Safari로 가서 영상을 재생하세요. 자막 창은 끌어서 옮길 수 있어요.": ["en": "Go to Safari and play a video. You can drag the subtitle window to move it.", "ja": "Safariで動画を再生してください。字幕ウインドウはドラッグで移動できます。", "zh-Hans": "前往 Safari 播放视频。字幕窗口可以拖动。", "es": "Ve a Safari y reproduce un vídeo. Puedes arrastrar la ventana de subtítulos.", "fr": "Allez dans Safari et lancez une vidéo. Vous pouvez faire glisser la fenêtre des sous-titres."],
        "가로 보기": ["en": "Landscape", "ja": "横向き", "zh-Hans": "横屏", "es": "Horizontal", "fr": "Paysage"],
        "가로 화면 줄 수: %ld줄": ["en": "Landscape lines: %ld", "ja": "横画面の行数: %ld行", "zh-Hans": "横屏行数：%ld行", "es": "Líneas en horizontal: %ld", "fr": "Lignes en paysage : %ld"],
        "가로 화면 창 폭: %@": ["en": "Landscape window width: %@", "ja": "横画面のウインドウ幅: %@", "zh-Hans": "横屏窗口宽度：%@", "es": "Ancho en horizontal: %@", "fr": "Largeur en paysage : %@"],
        "가로:세로 = %ld:1": ["en": "Width : height = %ld:1", "ja": "横：縦 = %ld:1", "zh-Hans": "宽：高 = %ld:1", "es": "Ancho : alto = %ld:1", "fr": "Largeur : hauteur = %ld:1"],
        "가운데": ["en": "Center", "ja": "中央", "zh-Hans": "居中", "es": "Centro", "fr": "Centre"],
        "경로": ["en": "Path", "ja": "経路", "zh-Hans": "路径", "es": "Ruta", "fr": "Chemin"],
        "글자": ["en": "Text", "ja": "文字", "zh-Hans": "文字", "es": "Texto", "fr": "Texte"],
        "글자 크기 %ldpt": ["en": "Text size %ldpt", "ja": "文字サイズ %ldpt", "zh-Hans": "字号 %ldpt", "es": "Tamaño de texto %ldpt", "fr": "Taille du texte %ldpt"],
        "글자색": ["en": "Text color", "ja": "文字の色", "zh-Hans": "文字颜色", "es": "Color del texto", "fr": "Couleur du texte"],
        "기기 AI 모델을 내려받는 중이에요": ["en": "The on-device AI model is downloading", "ja": "デバイスのAIモデルをダウンロード中です", "zh-Hans": "正在下载设备端 AI 模型", "es": "Se está descargando el modelo de IA del dispositivo", "fr": "Le modèle d'IA de l'appareil est en cours de téléchargement"],
        "기기 AI가 이 자막 언어를 지원하지 않아요": ["en": "On-device AI doesn't support this subtitle language", "ja": "デバイスのAIはこの字幕言語に対応していません", "zh-Hans": "设备端 AI 不支持此字幕语言", "es": "La IA del dispositivo no admite este idioma de subtítulos", "fr": "L'IA de l'appareil ne prend pas en charge cette langue de sous-titres"],
        "기기 설정 따르기": ["en": "Use device setting", "ja": "デバイスの設定に従う", "zh-Hans": "跟随设备设置", "es": "Usar ajuste del dispositivo", "fr": "Utiliser le réglage de l'appareil"],
        "기기 안의 Apple Intelligence가 번역을 더 자연스럽게 고쳐요. 인터넷을 쓰지 않아요.": ["en": "Apple Intelligence on your device makes translations more natural. No internet is used.", "ja": "デバイス上のApple Intelligenceが翻訳をより自然にします。インターネットは使いません。", "zh-Hans": "设备上的 Apple Intelligence 会让翻译更自然。不使用网络。", "es": "Apple Intelligence en tu dispositivo hace las traducciones más naturales. No usa internet.", "fr": "Apple Intelligence sur votre appareil rend les traductions plus naturelles. Aucune connexion Internet."],
        "기다리는 중…": ["en": "Waiting…", "ja": "待機中…", "zh-Hans": "等待中…", "es": "Esperando…", "fr": "En attente…"],
        "기록": ["en": "Log", "ja": "記録", "zh-Hans": "记录", "es": "Registro", "fr": "Journal"],
        "기본값으로 되돌리기": ["en": "Reset to defaults", "ja": "初期設定に戻す", "zh-Hans": "恢复默认", "es": "Restablecer valores", "fr": "Réinitialiser"],
        "꺼짐": ["en": "Off", "ja": "オフ", "zh-Hans": "关", "es": "Desactivado", "fr": "Désactivé"],
        "끊김(gap) / 최대": ["en": "Gaps / max", "ja": "途切れ / 最大", "zh-Hans": "中断 / 最大", "es": "Cortes / máx.", "fr": "Coupures / max"],
        "넓게": ["en": "Wide", "ja": "広め", "zh-Hans": "宽", "es": "Ancho", "fr": "Large"],
        "네, 그 점검이 끝나면 연락드리겠습니다.": ["en": "Sure, I'll contact you once the check is done.", "ja": "はい、点検が終わりましたらご連絡します。", "zh-Hans": "好的，检查结束后我会联系您。", "es": "Sí, le avisaré cuando termine la revisión.", "fr": "Oui, je vous contacterai une fois la vérification terminée."],
        "노란 글씨 (잘 보이게)": ["en": "Yellow text (high visibility)", "ja": "黄色い文字（見やすく）", "zh-Hans": "黄色文字（醒目）", "es": "Texto amarillo (alta visibilidad)", "fr": "Texte jaune (bien visible)"],
        "대기 중": ["en": "Idle", "ja": "待機中", "zh-Hans": "待机", "es": "En espera", "fr": "En veille"],
        "리포트": ["en": "Report", "ja": "レポート", "zh-Hans": "报告", "es": "Informe", "fr": "Rapport"],
        "마이크 미사용": ["en": "Microphone not used", "ja": "マイク未使用", "zh-Hans": "未使用麦克风", "es": "Micrófono no usado", "fr": "Micro non utilisé"],
        "마이크 버퍼 %ld개는 읽지 않고 폐기": ["en": "%ld microphone buffers discarded unread", "ja": "マイクのバッファ %ld 件は読まずに破棄", "zh-Hans": "%ld 个麦克风缓冲区未读取即丢弃", "es": "%ld búferes de micrófono descartados sin leer", "fr": "%ld tampons micro supprimés sans lecture"],
        "마지막 갱신": ["en": "Last updated", "ja": "最終更新", "zh-Hans": "最后更新", "es": "Última actualización", "fr": "Dernière mise à jour"],
        "마지막 타임스탬프": ["en": "Last timestamp", "ja": "最後のタイムスタンプ", "zh-Hans": "最后时间戳", "es": "Última marca de tiempo", "fr": "Dernier horodatage"],
        "메모리 (현재/최대)": ["en": "Memory (now/peak)", "ja": "メモリ（現在/最大）", "zh-Hans": "内存（当前/峰值）", "es": "Memoria (actual/máx.)", "fr": "Mémoire (actuelle/max)"],
        "무음 버퍼": ["en": "Silent buffers", "ja": "無音バッファ", "zh-Hans": "静音缓冲区", "es": "Búferes silenciosos", "fr": "Tampons silencieux"],
        "미리 번역 (말하는 중)": ["en": "Preview translations (while speaking)", "ja": "先行翻訳（話している途中）", "zh-Hans": "预翻译（说话中）", "es": "Traducciones previas (mientras habla)", "fr": "Traductions provisoires (pendant la parole)"],
        "미리보기": ["en": "Preview", "ja": "プレビュー", "zh-Hans": "预览", "es": "Vista previa", "fr": "Aperçu"],
        "밀려서 건너뛴 문장": ["en": "Skipped (backlog)", "ja": "遅れて飛ばした文", "zh-Hans": "因积压跳过的句子", "es": "Frases omitidas (retraso)", "fr": "Phrases ignorées (retard)"],
        "받기": ["en": "Get", "ja": "ダウンロード", "zh-Hans": "下载", "es": "Descargar", "fr": "Télécharger"],
        "받아 둔 언어는 인터넷 없이 바로 쓸 수 있어요. 받지 않은 언어도 시작을 누르면 자동으로 받아요. '삭제'를 누르면 iOS가 적당한 때에 저장 공간을 정리해요.": ["en": "Downloaded languages work right away without internet. Languages you haven't downloaded are fetched automatically when you tap Start. After 'Delete', iOS frees the storage when it sees fit.", "ja": "ダウンロード済みの言語はインターネットなしですぐ使えます。未ダウンロードの言語も開始を押すと自動でダウンロードします。「削除」を押すと、iOSが適切なタイミングで容量を整理します。", "zh-Hans": "已下载的语言无需网络即可使用。未下载的语言在点按开始时也会自动下载。点按“删除”后，iOS 会在合适的时候释放存储空间。", "es": "Los idiomas descargados funcionan al instante sin internet. Los que no hayas descargado se obtienen automáticamente al tocar Iniciar. Tras 'Eliminar', iOS libera el espacio cuando lo considere oportuno.", "fr": "Les langues téléchargées fonctionnent tout de suite sans Internet. Les autres sont téléchargées automatiquement quand vous touchez Démarrer. Après « Supprimer », iOS libère l'espace au moment opportun."],
        "받은 오디오 (원본 기준)": ["en": "Audio received (source)", "ja": "受信した音声（元データ）", "zh-Hans": "已接收音频（原始）", "es": "Audio recibido (origen)", "fr": "Audio reçu (source)"],
        "받음": ["en": "Downloaded", "ja": "ダウンロード済み", "zh-Hans": "已下载", "es": "Descargado", "fr": "Téléchargé"],
        "방송 화면 다시 열기": ["en": "Reopen broadcast screen", "ja": "ブロードキャスト画面を再表示", "zh-Hans": "重新打开直播界面", "es": "Reabrir pantalla de transmisión", "fr": "Rouvrir l'écran de diffusion"],
        "방송 화면이 안 보이면 아래 버튼을 눌러 주세요. 'LiveSub'가 선택됐는지, '방송 시작'을 눌렀는지 확인해 주세요.": ["en": "If you don't see the broadcast screen, tap the button below. Make sure 'LiveSub' is selected and that you tapped 'Start Broadcast'.", "ja": "ブロードキャスト画面が見えない場合は下のボタンを押してください。「LiveSub」が選ばれているか、「ブロードキャストを開始」を押したか確認してください。", "zh-Hans": "如果看不到直播界面，请点按下方按钮。请确认已选择“LiveSub”并点按了“开始直播”。", "es": "Si no ves la pantalla de transmisión, toca el botón de abajo. Comprueba que 'LiveSub' esté seleccionado y que tocaste 'Iniciar transmisión'.", "fr": "Si l'écran de diffusion n'apparaît pas, touchez le bouton ci-dessous. Vérifiez que « LiveSub » est sélectionné et que vous avez touché « Commencer la diffusion »."],
        "배경": ["en": "Background", "ja": "背景", "zh-Hans": "背景", "es": "Fondo", "fr": "Arrière-plan"],
        "배경 진하기 %ld%%": ["en": "Background opacity %ld%%", "ja": "背景の濃さ %ld%%", "zh-Hans": "背景不透明度 %ld%%", "es": "Opacidad del fondo %ld%%", "fr": "Opacité du fond %ld%%"],
        "배경색": ["en": "Background color", "ja": "背景色", "zh-Hans": "背景颜色", "es": "Color de fondo", "fr": "Couleur du fond"],
        "번역": ["en": "Translation", "ja": "翻訳", "zh-Hans": "翻译", "es": "Traducción", "fr": "Traduction"],
        "번역 %.0f ms": ["en": "Translated in %.0f ms", "ja": "翻訳 %.0f ms", "zh-Hans": "翻译 %.0f ms", "es": "Traducido en %.0f ms", "fr": "Traduit en %.0f ms"],
        "번역 (기기 내)": ["en": "Translation (on-device)", "ja": "翻訳（デバイス内）", "zh-Hans": "翻译（设备端）", "es": "Traducción (en el dispositivo)", "fr": "Traduction (sur l'appareil)"],
        "번역 언어 팩": ["en": "Translation language packs", "ja": "翻訳の言語パック", "zh-Hans": "翻译语言包", "es": "Paquetes de idioma de traducción", "fr": "Packs de langue de traduction"],
        "번역 언어 팩은 '영상 언어 → 자막 언어' 조합마다 받아요. 첫 화면에서 언어를 바꾼 뒤 여기서 받거나, 시작을 누르면 자동으로 받으라고 안내해요. 받은 번역 언어 팩은 iOS 설정의 '번역' 앱 항목에서 지울 수 있어요.": ["en": "Translation packs are downloaded per 'video language → subtitle language' pair. Change the languages on the first screen and download here, or tap Start and you'll be prompted. You can delete translation packs under the Translate app in iOS Settings.", "ja": "翻訳の言語パックは「動画の言語 → 字幕の言語」の組み合わせごとにダウンロードします。最初の画面で言語を変えてからここでダウンロードするか、開始を押すと案内が出ます。ダウンロードした言語パックはiOSの設定の「翻訳」から削除できます。", "zh-Hans": "翻译语言包按“视频语言 → 字幕语言”组合下载。在首页更改语言后可在此下载，或点按开始时会提示下载。已下载的翻译语言包可在 iOS“设置”的“翻译”中删除。", "es": "Los paquetes de traducción se descargan por cada par 'idioma del vídeo → idioma de subtítulos'. Cambia los idiomas en la primera pantalla y descárgalos aquí, o toca Iniciar y se te pedirá. Puedes eliminarlos en la app Traducir dentro de Ajustes de iOS.", "fr": "Les packs de traduction se téléchargent pour chaque paire « langue de la vidéo → langue des sous-titres ». Changez les langues sur le premier écran puis téléchargez ici, ou touchez Démarrer pour être invité à le faire. Vous pouvez les supprimer dans l'app Traduire des Réglages d'iOS."],
        "번역 언어 팩을 받아 주세요": ["en": "Please download the translation language pack", "ja": "翻訳の言語パックをダウンロードしてください", "zh-Hans": "请下载翻译语言包", "es": "Descarga el paquete de idioma de traducción", "fr": "Téléchargez le pack de langue de traduction"],
        "번역 오류: %@": ["en": "Translation error: %@", "ja": "翻訳エラー: %@", "zh-Hans": "翻译错误：%@", "es": "Error de traducción: %@", "fr": "Erreur de traduction : %@"],
        "변환 실패": ["en": "Conversion failures", "ja": "変換失敗", "zh-Hans": "转换失败", "es": "Fallos de conversión", "fr": "Échecs de conversion"],
        "변환 후 최대 Peak": ["en": "Converted max peak", "ja": "変換後の最大ピーク", "zh-Hans": "转换后最大峰值", "es": "Pico máx. convertido", "fr": "Crête max convertie"],
        "변환된 오디오": ["en": "Converted audio", "ja": "変換後の音声", "zh-Hans": "转换后的音频", "es": "Audio convertido", "fr": "Audio converti"],
        "보통": ["en": "Medium", "ja": "普通", "zh-Hans": "中等", "es": "Medio", "fr": "Moyen"],
        "분석기 오류: %@": ["en": "Analyzer error: %@", "ja": "解析エラー: %@", "zh-Hans": "分析器错误：%@", "es": "Error del analizador: %@", "fr": "Erreur de l'analyseur : %@"],
        "사용 가능": ["en": "Available", "ja": "利用可能", "zh-Hans": "可用", "es": "Disponible", "fr": "Disponible"],
        "삭제": ["en": "Delete", "ja": "削除", "zh-Hans": "删除", "es": "Eliminar", "fr": "Supprimer"],
        "설정에서 Apple Intelligence를 켜면 쓸 수 있어요": ["en": "Turn on Apple Intelligence in Settings to use this", "ja": "設定でApple Intelligenceをオンにすると使えます", "zh-Hans": "在“设置”中打开 Apple Intelligence 即可使用", "es": "Activa Apple Intelligence en Ajustes para usarlo", "fr": "Activez Apple Intelligence dans Réglages pour l'utiliser"],
        "세로 보기": ["en": "Portrait", "ja": "縦向き", "zh-Hans": "竖屏", "es": "Vertical", "fr": "Portrait"],
        "세로 화면 줄 수: %ld줄": ["en": "Portrait lines: %ld", "ja": "縦画面の行数: %ld行", "zh-Hans": "竖屏行数：%ld行", "es": "Líneas en vertical: %ld", "fr": "Lignes en portrait : %ld"],
        "소리 캡처": ["en": "Audio capture", "ja": "音声キャプチャ", "zh-Hans": "声音捕获", "es": "Captura de audio", "fr": "Capture audio"],
        "소리 캡처 점검": ["en": "Audio capture check", "ja": "音声キャプチャの確認", "zh-Hans": "声音捕获检查", "es": "Comprobación de captura", "fr": "Vérification de la capture"],
        "소리 캡처 측정값": ["en": "Audio capture measurements", "ja": "音声キャプチャの測定値", "zh-Hans": "声音捕获测量值", "es": "Mediciones de captura", "fr": "Mesures de capture"],
        "소리, 대사, 자막은 모두 이 기기 안에서만 처리되고 저장되지 않아요.": ["en": "Audio, speech and subtitles are processed only on this device and never saved.", "ja": "音声・セリフ・字幕はすべてこのデバイス内だけで処理され、保存されません。", "zh-Hans": "声音、台词和字幕都只在本设备上处理，且不会保存。", "es": "El audio, el diálogo y los subtítulos se procesan solo en este dispositivo y no se guardan.", "fr": "Le son, les dialogues et les sous-titres sont traités uniquement sur cet appareil et ne sont jamais enregistrés."],
        "스타일": ["en": "Style", "ja": "スタイル", "zh-Hans": "样式", "es": "Estilo", "fr": "Style"],
        "시작": ["en": "Start", "ja": "開始", "zh-Hans": "开始", "es": "Iniciar", "fr": "Démarrer"],
        "시작 누름": ["en": "Start pressed", "ja": "開始を押した", "zh-Hans": "已按开始", "es": "Inicio pulsado", "fr": "Démarrage touché"],
        "시작하지 못했어요": ["en": "Couldn't start", "ja": "開始できませんでした", "zh-Hans": "无法开始", "es": "No se pudo iniciar", "fr": "Impossible de démarrer"],
        "실시간 자막 (기본)": ["en": "Live captions (default)", "ja": "ライブキャプション（標準）", "zh-Hans": "实时字幕（默认）", "es": "Subtítulos en vivo (predeterminado)", "fr": "Sous-titres en direct (par défaut)"],
        "실제 소리 감지 (최대 Peak > -40 dBFS)": ["en": "Real sound detected (max peak > -40 dBFS)", "ja": "実際の音を検出（最大ピーク > -40 dBFS）", "zh-Hans": "检测到真实声音（最大峰值 > -40 dBFS）", "es": "Sonido real detectado (pico máx. > -40 dBFS)", "fr": "Son réel détecté (crête max > -40 dBFS)"],
        "실행 중": ["en": "Running", "ja": "実行中", "zh-Hans": "运行中", "es": "En marcha", "fr": "En cours"],
        "아, 그게 오늘이었나요?": ["en": "Oh, was that today?", "ja": "あ、それって今日でしたっけ？", "zh-Hans": "啊，那是今天吗？", "es": "Ah, ¿era hoy?", "fr": "Ah, c'était aujourd'hui ?"],
        "아래": ["en": "Bottom", "ja": "下", "zh-Hans": "底部", "es": "Abajo", "fr": "Bas"],
        "아주 넓게": ["en": "Extra wide", "ja": "とても広く", "zh-Hans": "很宽", "es": "Muy ancho", "fr": "Très large"],
        "아직 없음": ["en": "Nothing yet", "ja": "まだありません", "zh-Hans": "暂无", "es": "Nada todavía", "fr": "Rien pour l'instant"],
        "앱 언어": ["en": "App language", "ja": "アプリの言語", "zh-Hans": "应用语言", "es": "Idioma de la app", "fr": "Langue de l'app"],
        "앱 오디오 버퍼": ["en": "App audio buffers", "ja": "アプリ音声バッファ", "zh-Hans": "应用音频缓冲区", "es": "Búferes de audio de apps", "fr": "Tampons audio des apps"],
        "앱 오디오 버퍼 수신": ["en": "App audio buffers received", "ja": "アプリ音声バッファを受信", "zh-Hans": "已接收应用音频缓冲区", "es": "Búferes de audio recibidos", "fr": "Tampons audio reçus"],
        "앱으로 PCM 전달": ["en": "PCM delivered to app", "ja": "アプリへPCMを転送", "zh-Hans": "PCM 已传送到应用", "es": "PCM entregado a la app", "fr": "PCM transmis à l'app"],
        "언어 다운로드": ["en": "Language downloads", "ja": "言語のダウンロード", "zh-Hans": "语言下载", "es": "Descargas de idiomas", "fr": "Téléchargements de langues"],
        "언어 다운로드 관리": ["en": "Manage language downloads", "ja": "言語のダウンロード管理", "zh-Hans": "管理语言下载", "es": "Gestionar descargas de idiomas", "fr": "Gérer les téléchargements de langues"],
        "언어 팩 다운로드 필요": ["en": "Language pack download needed", "ja": "言語パックのダウンロードが必要", "zh-Hans": "需要下载语言包", "es": "Hay que descargar el paquete de idioma", "fr": "Téléchargement du pack de langue requis"],
        "언어 팩 받기": ["en": "Download language pack", "ja": "言語パックをダウンロード", "zh-Hans": "下载语言包", "es": "Descargar paquete de idioma", "fr": "Télécharger le pack de langue"],
        "언어 팩 준비됨 ✅": ["en": "Language pack ready ✅", "ja": "言語パック準備完了 ✅", "zh-Hans": "语言包已就绪 ✅", "es": "Paquete de idioma listo ✅", "fr": "Pack de langue prêt ✅"],
        "역행(Seek 등)": ["en": "Backward jumps (seek etc.)", "ja": "逆戻り（シークなど）", "zh-Hans": "回退（拖动进度等）", "es": "Saltos atrás (búsqueda, etc.)", "fr": "Retours en arrière (recherche, etc.)"],
        "연결됨": ["en": "Connected", "ja": "接続済み", "zh-Hans": "已连接", "es": "Conectado", "fr": "Connecté"],
        "열린 화면에서 'LiveSub'가 선택된 상태로 '방송 시작'을 누르면 소리 캡처가 시작돼요.": ["en": "On the screen that opened, with 'LiveSub' selected, tap 'Start Broadcast' to begin audio capture.", "ja": "表示された画面で「LiveSub」が選ばれた状態で「ブロードキャストを開始」を押すと音声キャプチャが始まります。", "zh-Hans": "在打开的界面中选择“LiveSub”，然后点按“开始直播”即可开始捕获声音。", "es": "En la pantalla que se abrió, con 'LiveSub' seleccionado, toca 'Iniciar transmisión' para empezar a capturar el audio.", "fr": "Sur l'écran ouvert, avec « LiveSub » sélectionné, touchez « Commencer la diffusion » pour lancer la capture audio."],
        "영상 버퍼(폐기)": ["en": "Video buffers (discarded)", "ja": "映像バッファ（破棄）", "zh-Hans": "视频缓冲区（已丢弃）", "es": "Búferes de vídeo (descartados)", "fr": "Tampons vidéo (supprimés)"],
        "영상 속 말을 실시간 번역 자막으로": ["en": "Live translated subtitles for any video", "ja": "動画の音声をリアルタイム翻訳字幕に", "zh-Hans": "把视频里的话变成实时翻译字幕", "es": "Subtítulos traducidos en vivo para tus vídeos", "fr": "Sous-titres traduits en direct pour vos vidéos"],
        "영상 언어": ["en": "Video language", "ja": "動画の言語", "zh-Hans": "视频语言", "es": "Idioma del vídeo", "fr": "Langue de la vidéo"],
        "영상 언어 (음성 인식 모델)": ["en": "Video languages (speech models)", "ja": "動画の言語（音声認識モデル）", "zh-Hans": "视频语言（语音识别模型）", "es": "Idiomas del vídeo (modelos de voz)", "fr": "Langues de la vidéo (modèles vocaux)"],
        "영상 언어와 자막 언어가 같아요. 자막 언어를 바꿔 주세요.": ["en": "The video and subtitle languages are the same. Please change the subtitle language.", "ja": "動画の言語と字幕の言語が同じです。字幕の言語を変更してください。", "zh-Hans": "视频语言与字幕语言相同。请更改字幕语言。", "es": "El idioma del vídeo y el de los subtítulos son iguales. Cambia el idioma de los subtítulos.", "fr": "La langue de la vidéo et celle des sous-titres sont identiques. Changez la langue des sous-titres."],
        "영상 언어와 자막 언어가 같음": ["en": "Video and subtitle languages are the same", "ja": "動画と字幕の言語が同じ", "zh-Hans": "视频和字幕语言相同", "es": "Mismo idioma de vídeo y subtítulos", "fr": "Même langue pour la vidéo et les sous-titres"],
        "영상 언어와 자막 언어를 고르고 시작을 누르세요.": ["en": "Choose the video and subtitle languages, then tap Start.", "ja": "動画の言語と字幕の言語を選んで開始を押してください。", "zh-Hans": "选择视频语言和字幕语言，然后点按开始。", "es": "Elige el idioma del vídeo y de los subtítulos y toca Iniciar.", "fr": "Choisissez la langue de la vidéo et des sous-titres, puis touchez Démarrer."],
        "영어": ["en": "English", "ja": "英語", "zh-Hans": "英语", "es": "Inglés", "fr": "Anglais"],
        "영화 자막": ["en": "Movie subtitles", "ja": "映画字幕", "zh-Hans": "电影字幕", "es": "Subtítulos de cine", "fr": "Sous-titres de film"],
        "오디오 세션 설정 실패: %@": ["en": "Audio session setup failed: %@", "ja": "オーディオセッションの設定に失敗: %@", "zh-Hans": "音频会话设置失败：%@", "es": "Error al configurar la sesión de audio: %@", "fr": "Échec de la configuration de la session audio : %@"],
        "오류": ["en": "Error", "ja": "エラー", "zh-Hans": "错误", "es": "Error", "fr": "Erreur"],
        "오류: ": ["en": "Error: ", "ja": "エラー: ", "zh-Hans": "错误：", "es": "Error: ", "fr": "Erreur : "],
        "왼쪽": ["en": "Left", "ja": "左", "zh-Hans": "左", "es": "Izquierda", "fr": "Gauche"],
        "원본 %.0f dBFS / 변환 후 %.0f dBFS": ["en": "Source %.0f dBFS / converted %.0f dBFS", "ja": "元 %.0f dBFS / 変換後 %.0f dBFS", "zh-Hans": "原始 %.0f dBFS / 转换后 %.0f dBFS", "es": "Origen %.0f dBFS / convertido %.0f dBFS", "fr": "Source %.0f dBFS / converti %.0f dBFS"],
        "원본 최대 Peak": ["en": "Source max peak", "ja": "元データの最大ピーク", "zh-Hans": "原始最大峰值", "es": "Pico máx. de origen", "fr": "Crête max source"],
        "원본 형식": ["en": "Source format", "ja": "元の形式", "zh-Hans": "原始格式", "es": "Formato de origen", "fr": "Format source"],
        "위": ["en": "Top", "ja": "上", "zh-Hans": "顶部", "es": "Arriba", "fr": "Haut"],
        "위치 (창 안)": ["en": "Position (in window)", "ja": "位置（ウインドウ内）", "zh-Hans": "位置（窗口内）", "es": "Posición (en la ventana)", "fr": "Position (dans la fenêtre)"],
        "음성 인식": ["en": "Speech recognition", "ja": "音声認識", "zh-Hans": "语音识别", "es": "Reconocimiento de voz", "fr": "Reconnaissance vocale"],
        "음성 인식 (기기 내)": ["en": "Speech recognition (on-device)", "ja": "音声認識（デバイス内）", "zh-Hans": "语音识别（设备端）", "es": "Reconocimiento de voz (en el dispositivo)", "fr": "Reconnaissance vocale (sur l'appareil)"],
        "음성 인식 권한이 필요합니다 (설정 → LiveSubtitle)": ["en": "Speech recognition permission is required (Settings → LiveSub)", "ja": "音声認識の許可が必要です（設定 → LiveSub）", "zh-Hans": "需要语音识别权限（设置 → LiveSub）", "es": "Se necesita permiso de reconocimiento de voz (Ajustes → LiveSub)", "fr": "L'autorisation de reconnaissance vocale est requise (Réglages → LiveSub)"],
        "음성 인식과 번역을 준비하고 있어요.": ["en": "Getting speech recognition and translation ready.", "ja": "音声認識と翻訳を準備しています。", "zh-Hans": "正在准备语音识别和翻译。", "es": "Preparando el reconocimiento de voz y la traducción.", "fr": "Préparation de la reconnaissance vocale et de la traduction."],
        "이 기기는 Apple Intelligence를 지원하지 않아요": ["en": "This device doesn't support Apple Intelligence", "ja": "このデバイスはApple Intelligenceに対応していません", "zh-Hans": "此设备不支持 Apple Intelligence", "es": "Este dispositivo no es compatible con Apple Intelligence", "fr": "Cet appareil ne prend pas en charge Apple Intelligence"],
        "이 기기는 PiP(화면 속 화면)를 지원하지 않습니다": ["en": "This device doesn't support Picture in Picture", "ja": "このデバイスはピクチャ・イン・ピクチャに対応していません", "zh-Hans": "此设备不支持画中画", "es": "Este dispositivo no admite imagen dentro de imagen", "fr": "Cet appareil ne prend pas en charge l'image dans l'image"],
        "이 기기는 SpeechTranscriber를 지원하지 않습니다 (DictationTranscriber 대체는 다음 단계에서 추가)": ["en": "This device doesn't support SpeechTranscriber", "ja": "このデバイスはSpeechTranscriberに対応していません", "zh-Hans": "此设备不支持 SpeechTranscriber", "es": "Este dispositivo no admite SpeechTranscriber", "fr": "Cet appareil ne prend pas en charge SpeechTranscriber"],
        "이 언어 조합은 기기 번역에서 지원하지 않아요.": ["en": "On-device translation doesn't support this language pair.", "ja": "この言語の組み合わせはデバイス翻訳では対応していません。", "zh-Hans": "设备端翻译不支持此语言组合。", "es": "La traducción en el dispositivo no admite esta combinación de idiomas.", "fr": "La traduction sur l'appareil ne prend pas en charge cette paire de langues."],
        "이 언어 조합은 지원되지 않음": ["en": "Language pair not supported", "ja": "この言語の組み合わせは非対応", "zh-Hans": "不支持此语言组合", "es": "Combinación no compatible", "fr": "Paire de langues non prise en charge"],
        "인식 결과 오류: %@": ["en": "Recognition result error: %@", "ja": "認識結果エラー: %@", "zh-Hans": "识别结果错误：%@", "es": "Error en el resultado del reconocimiento: %@", "fr": "Erreur de résultat de reconnaissance : %@"],
        "일본어": ["en": "Japanese", "ja": "日本語", "zh-Hans": "日语", "es": "Japonés", "fr": "Japonais"],
        "입력된 오디오": ["en": "Audio input", "ja": "入力された音声", "zh-Hans": "已输入音频", "es": "Audio introducido", "fr": "Audio en entrée"],
        "자동": ["en": "Auto", "ja": "自動", "zh-Hans": "自动", "es": "Auto", "fr": "Auto"],
        "자동: 아이폰을 가로로 돌리면 넓고 얇은 창으로 바뀌어요. iOS 제약으로 자막 창은 투명하게 만들 수 없어요.": ["en": "Auto: when you turn your iPhone sideways, the window becomes wide and thin. Due to iOS limits, the subtitle window can't be transparent.", "ja": "自動: iPhoneを横にすると、横長の細いウインドウに変わります。iOSの制約により字幕ウインドウは透明にできません。", "zh-Hans": "自动：将 iPhone 横过来时，窗口会变成又宽又窄的样式。受 iOS 限制，字幕窗口无法设为透明。", "es": "Auto: al girar el iPhone en horizontal, la ventana se vuelve ancha y delgada. Por limitaciones de iOS, la ventana de subtítulos no puede ser transparente.", "fr": "Auto : en tournant l'iPhone à l'horizontale, la fenêtre devient large et fine. En raison des limites d'iOS, la fenêtre des sous-titres ne peut pas être transparente."],
        "자막": ["en": "Subtitles", "ja": "字幕", "zh-Hans": "字幕", "es": "Subtítulos", "fr": "Sous-titres"],
        "자막 모양": ["en": "Subtitle style", "ja": "字幕の見た目", "zh-Hans": "字幕样式", "es": "Estilo de subtítulos", "fr": "Style des sous-titres"],
        "자막 모양 바꾸기": ["en": "Change subtitle style", "ja": "字幕の見た目を変更", "zh-Hans": "更改字幕样式", "es": "Cambiar estilo de subtítulos", "fr": "Modifier le style des sous-titres"],
        "자막 미리보기": ["en": "Subtitle preview", "ja": "字幕プレビュー", "zh-Hans": "字幕预览", "es": "Vista previa de subtítulos", "fr": "Aperçu des sous-titres"],
        "자막 시작": ["en": "Start subtitles", "ja": "字幕を開始", "zh-Hans": "开始字幕", "es": "Iniciar subtítulos", "fr": "Démarrer les sous-titres"],
        "자막 언어": ["en": "Subtitle language", "ja": "字幕の言語", "zh-Hans": "字幕语言", "es": "Idioma de subtítulos", "fr": "Langue des sous-titres"],
        "자막 중단": ["en": "Stop subtitles", "ja": "字幕を停止", "zh-Hans": "停止字幕", "es": "Detener subtítulos", "fr": "Arrêter les sous-titres"],
        "자막 창": ["en": "Subtitle window", "ja": "字幕ウインドウ", "zh-Hans": "字幕窗口", "es": "Ventana de subtítulos", "fr": "Fenêtre des sous-titres"],
        "자막 창 다시 띄우기": ["en": "Show subtitle window again", "ja": "字幕ウインドウを再表示", "zh-Hans": "重新显示字幕窗口", "es": "Volver a mostrar la ventana de subtítulos", "fr": "Réafficher la fenêtre des sous-titres"],
        "자막 창 모양": ["en": "Subtitle window shape", "ja": "字幕ウインドウの形", "zh-Hans": "字幕窗口形状", "es": "Forma de la ventana", "fr": "Forme de la fenêtre"],
        "자막 창 크기": ["en": "Subtitle window size", "ja": "字幕ウインドウのサイズ", "zh-Hans": "字幕窗口大小", "es": "Tamaño de la ventana", "fr": "Taille de la fenêtre"],
        "전송 대기열 폐기": ["en": "Dropped from send queue", "ja": "送信キューから破棄", "zh-Hans": "发送队列丢弃", "es": "Descartados de la cola de envío", "fr": "Supprimés de la file d'envoi"],
        "정렬": ["en": "Alignment", "ja": "配置", "zh-Hans": "对齐", "es": "Alineación", "fr": "Alignement"],
        "좁게": ["en": "Narrow", "ja": "狭め", "zh-Hans": "窄", "es": "Estrecho", "fr": "Étroit"],
        "주방은 어디에 있나요?": ["en": "Where is the kitchen?", "ja": "キッチンはどこですか？", "zh-Hans": "厨房在哪里？", "es": "¿Dónde está la cocina?", "fr": "Où est la cuisine ?"],
        "준비 실패: %@": ["en": "Setup failed: %@", "ja": "準備に失敗: %@", "zh-Hans": "准备失败：%@", "es": "Error de preparación: %@", "fr": "Échec de la préparation : %@"],
        "준비 중…": ["en": "Preparing…", "ja": "準備中…", "zh-Hans": "准备中…", "es": "Preparando…", "fr": "Préparation…"],
        "준비됨": ["en": "Ready", "ja": "準備完了", "zh-Hans": "就绪", "es": "Listo", "fr": "Prêt"],
        "줄 수를 늘리면 창이 세로로 커지고, 글자 크기를 키우면 창과 글자가 함께 커져요. 폭을 좁히면 창이 덜 납작해져서 더 크게 보여요. 실제 화면 속 크기는 자막 창을 두 손가락으로 벌리거나 오므려 맞추세요(최대 크기는 iOS가 정해요). 창을 화면 옆 끝으로 밀면 숨겨지고, 화살표를 당기면 다시 나와요.": ["en": "More lines make the window taller; a larger text size makes the window and text bigger together. A narrower width makes the window less flat, so it looks bigger. Pinch the subtitle window with two fingers to set its on-screen size (iOS sets the maximum). Swipe the window off the side of the screen to hide it, and pull the arrow to bring it back.", "ja": "行数を増やすとウインドウが縦に大きくなり、文字サイズを上げるとウインドウと文字が一緒に大きくなります。幅を狭くするとウインドウが平たくなくなり、大きく見えます。画面上の実際の大きさは字幕ウインドウを2本指で広げたりつまんだりして調整してください（最大サイズはiOSが決めます）。ウインドウを画面の端へスワイプすると隠れ、矢印を引くと戻ります。", "zh-Hans": "增加行数会让窗口变高；调大字号会让窗口和文字一起变大。宽度调窄后窗口不那么扁，看起来更大。屏幕上的实际大小请用两指捏合或张开字幕窗口来调整（最大尺寸由 iOS 决定）。把窗口滑到屏幕边缘即可隐藏，拉动箭头即可恢复。", "es": "Más líneas hacen la ventana más alta; un texto más grande agranda ventana y texto a la vez. Un ancho menor hace la ventana menos plana y se ve más grande. Pellizca la ventana con dos dedos para ajustar su tamaño en pantalla (iOS fija el máximo). Desliza la ventana fuera del borde para ocultarla y tira de la flecha para recuperarla.", "fr": "Plus de lignes rendent la fenêtre plus haute ; un texte plus grand agrandit la fenêtre et le texte ensemble. Une largeur plus étroite rend la fenêtre moins plate, donc plus grande. Pincez la fenêtre avec deux doigts pour régler sa taille à l'écran (iOS fixe la taille maximale). Faites glisser la fenêtre hors du bord de l'écran pour la masquer, et tirez sur la flèche pour la récupérer."],
        "중국어": ["en": "Chinese", "ja": "中国語", "zh-Hans": "中文", "es": "Chino", "fr": "Chinois"],
        "중단": ["en": "Stop", "ja": "停止", "zh-Hans": "停止", "es": "Detener", "fr": "Arrêter"],
        "중지됨": ["en": "Stopped", "ja": "停止済み", "zh-Hans": "已停止", "es": "Detenido", "fr": "Arrêté"],
        "지금 상태": ["en": "Current status", "ja": "現在の状態", "zh-Hans": "当前状态", "es": "Estado actual", "fr": "État actuel"],
        "지금 조합": ["en": "Current pair", "ja": "現在の組み合わせ", "zh-Hans": "当前组合", "es": "Par actual", "fr": "Paire actuelle"],
        "지금은 기기 AI를 쓸 수 없어요": ["en": "On-device AI isn't available right now", "ja": "現在デバイスのAIは使えません", "zh-Hans": "目前无法使用设备端 AI", "es": "La IA del dispositivo no está disponible ahora", "fr": "L'IA de l'appareil n'est pas disponible pour le moment"],
        "진행": ["en": "Progress", "ja": "進行状況", "zh-Hans": "进度", "es": "Progreso", "fr": "Progression"],
        "처음 한 번만 받으면 이후에는 인터넷 없이 동작해요.": ["en": "Download once; after that it works without internet.", "ja": "最初に一度ダウンロードすれば、その後はインターネットなしで動作します。", "zh-Hans": "只需下载一次，之后无需网络即可使用。", "es": "Descárgalo una vez; después funciona sin internet.", "fr": "Un seul téléchargement suffit ; ensuite, tout fonctionne sans Internet."],
        "첫 결과까지": ["en": "Time to first result", "ja": "最初の結果まで", "zh-Hans": "首个结果耗时", "es": "Hasta el primer resultado", "fr": "Délai du premier résultat"],
        "초기화": ["en": "Reset", "ja": "リセット", "zh-Hans": "重置", "es": "Restablecer", "fr": "Réinitialiser"],
        "켜짐": ["en": "On", "ja": "オン", "zh-Hans": "开", "es": "Activado", "fr": "Activé"],
        "평균 번역 시간": ["en": "Average translation time", "ja": "平均翻訳時間", "zh-Hans": "平均翻译时间", "es": "Tiempo medio de traducción", "fr": "Temps moyen de traduction"],
        "한국어": ["en": "Korean", "ja": "韓国語", "zh-Hans": "韩语", "es": "Coreano", "fr": "Coréen"],
        "현재 음량 RMS / Peak": ["en": "Current level RMS / peak", "ja": "現在の音量 RMS / ピーク", "zh-Hans": "当前音量 RMS / 峰值", "es": "Nivel actual RMS / pico", "fr": "Niveau actuel RMS / crête"],
        "확인 전": ["en": "Not checked", "ja": "未確認", "zh-Hans": "未检查", "es": "Sin comprobar", "fr": "Non vérifié"],
        "확인 중…": ["en": "Checking…", "ja": "確認中…", "zh-Hans": "检查中…", "es": "Comprobando…", "fr": "Vérification…"],
        "확정 문장": ["en": "Final sentences", "ja": "確定した文", "zh-Hans": "已确定句子", "es": "Frases finales", "fr": "Phrases finales"],
        "확정 지연 (평균/최대)": ["en": "Final delay (avg/max)", "ja": "確定までの遅延（平均/最大）", "zh-Hans": "确定延迟（平均/最大）", "es": "Retraso final (media/máx.)", "fr": "Délai final (moy./max)"],
        "확정까지 %.1f초": ["en": "%.1fs to final", "ja": "確定まで %.1f秒", "zh-Hans": "确定耗时 %.1f秒", "es": "%.1f s hasta final", "fr": "%.1f s avant finalisation"],
    ]
}
