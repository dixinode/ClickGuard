import Foundation

/// Interface languages. English is the default regardless of the system language;
/// the user picks another one from the Language menu.
public enum AppLanguage: String, CaseIterable, Sendable {
    case en
    case lt
    case ru

    public static let `default`: AppLanguage = .en

    /// The language's own name, shown in the Language menu.
    public var nativeName: String {
        switch self {
        case .en: return "English"
        case .lt: return "Lietuvių"
        case .ru: return "Русский"
        }
    }

    /// Unknown or corrupted stored values fall back to English.
    public static func from(stored value: Any?) -> AppLanguage {
        guard let s = value as? String, let lang = AppLanguage(rawValue: s.lowercased()) else { return .default }
        return lang
    }
}

/// Every user-visible string. Format specifiers must match across languages
/// (checked by LocalizationTests).
public enum LKey: String, CaseIterable, Sendable {
    // Status
    case statusActive, statusPaused, statusNeedsAccess, statusError
    case detailNoAccess, detailSuspended, detailTapFailed, detailTapDisabled
    // Menu
    case menuStatusFmt
    case menuResume, menuGrantAccess, menuCheckAgain, menuRelaunch
    case menuProtection
    case menuRadiusFmt, menuIncrease, menuDecrease, menuRadiusHint, menuResetRadius
    case menuTest, menuExclusions, menuLogin, menuLoginPending, menuLanguage, menuQuit
    case radiusTooltip
    // Accessibility explanation
    case accessTitle, accessBody, buttonContinue, buttonCancel
    // Login item
    case loginErrorTitle, loginErrorHint, loginPendingTitle, loginPendingBody, buttonOpenSettings, buttonLater
    // Test window
    case testTitle, testStatusFmt, modeOff, modeSuppress, modeCorrect, abButton
    case testButton, buttonClicksFmt, testHint, tabLabel, resetCounters, sampleText
    case diagCheckbox, diagNoTap, diagSessionFmt, diagLastFmt, diagBypass, diagUpCorrected
    case gestureNone, gestureFmt, kindClean, kindFalse, kindDrag, countersFmt
    // Exclusions window
    case exclTitle, exclInfo, exclColApp, exclColID, exclAdd, exclRemove, exclNotInstalled, exclPrompt, exclNoBundleID
}

public enum L10n {
    public static func string(_ key: LKey, _ language: AppLanguage) -> String {
        table(language)[key] ?? english[key] ?? key.rawValue
    }

    public static func table(_ language: AppLanguage) -> [LKey: String] {
        switch language {
        case .en: return english
        case .lt: return lithuanian
        case .ru: return russian
        }
    }

    // MARK: - English

    static let english: [LKey: String] = [
        .statusActive: "Active",
        .statusPaused: "Paused",
        .statusNeedsAccess: "Needs access",
        .statusError: "Error",
        .detailNoAccess: "Filtering is off: Accessibility permission is missing.",
        .detailSuspended: "macOS disabled the filter three times within a minute. Normal input works. Choose “Resume filter”.",
        .detailTapFailed: "Could not attach the event filter. Make sure this exact ClickGuard.app is enabled in Accessibility, then choose “Relaunch ClickGuard”.",
        .detailTapDisabled: "The filter exists, but macOS keeps it disabled.",

        .menuStatusFmt: "ClickGuard · %@",
        .menuResume: "Resume filter",
        .menuGrantAccess: "Grant access…",
        .menuCheckAgain: "Check again",
        .menuRelaunch: "Relaunch ClickGuard",
        .menuProtection: "Protect against accidental drags",
        .menuRadiusFmt: "Tolerance radius · %d pt",
        .menuIncrease: "Increase radius by 1",
        .menuDecrease: "Decrease radius by 1",
        .menuRadiusHint: "If tabs still jitter, increase by 1.\nIf it is hard to start a selection, decrease by 1.",
        .menuResetRadius: "Reset radius to 4 pt",
        .menuTest: "Test a click…",
        .menuExclusions: "Excluded apps…",
        .menuLogin: "Open at login",
        .menuLoginPending: "Open at login (awaiting approval in Settings)",
        .menuLanguage: "Language",
        .menuQuit: "Quit ClickGuard",
        .radiusTooltip: "Distance on the desktop in points (pt), not physical Retina pixels. Movement with the left button held inside this radius from the press point is not treated as a drag.",

        .accessTitle: "ClickGuard needs Accessibility access",
        .accessBody: """
        To drop tiny mouse movements between pressing and releasing the left button, ClickGuard attaches a system mouse event filter (Quartz Event Tap). macOS allows this only for apps listed under Accessibility.

        ClickGuard does not read the keyboard, the screen or your files, sends nothing over the network and stores no coordinates.

        Next, System Settings → Privacy & Security → Accessibility will open. Turn on ClickGuard, then come back to the menu and choose “Check again”.
        """,
        .buttonContinue: "Continue",
        .buttonCancel: "Cancel",

        .loginErrorTitle: "Could not change “Open at login”",
        .loginErrorHint: "Check System Settings → General → Login Items.",
        .loginPendingTitle: "Open at login awaits approval",
        .loginPendingBody: "macOS asks you to approve ClickGuard in System Settings → General → Login Items. Until then it will not open at login.",
        .buttonOpenSettings: "Open Settings",
        .buttonLater: "Later",

        .testTitle: "ClickGuard · Test a click",
        .testStatusFmt: "ClickGuard · %@ · radius %d pt",
        .modeOff: "Off",
        .modeSuppress: "Suppress drags",
        .modeCorrect: "Suppress + correct release (exp.)",
        .abButton: "A/B  (⌘B)",
        .testButton: "Test button",
        .buttonClicksFmt: "Button presses: %d",
        .testHint: "Click the square the way you click a tab, and drag it now and then. A false move means the square moved, but no farther than the radius. A drag means it moved farther than the radius in one press.",
        .tabLabel: "Tab",
        .resetCounters: "Reset counters",
        .sampleText: "Select a short piece of this text, double-click a word, triple-click a line. Shift-click extends the selection. Check that a selection starts without extra effort at the current radius.",
        .diagCheckbox: "Filter diagnostics (session totals only, kept in memory)",
        .diagNoTap: "The filter is not attached (paused or no access): no pre-filter data.",
        .diagSessionFmt: "Session: presses %d, releases %d, drags in %d, suppressed %d\nprotected clicks %d, drags %d, bypassed %d, corrected releases %d",
        .diagLastFmt: "Last gesture before the filter: drags %d, suppressed %d, max deviation %.2f pt, released at %.2f pt",
        .diagBypass: ", bypassed",
        .diagUpCorrected: ", release corrected",
        .gestureNone: "Last gesture (AppKit): —",
        .gestureFmt: "Last gesture (AppKit): drag events %d, max deviation %.2f pt, released at %.2f pt, square moved %.2f pt — %@",
        .kindClean: "clean click",
        .kindFalse: "FALSE MOVE",
        .kindDrag: "drag",
        .countersFmt: "Clean clicks: %d   False moves: %d   Drags: %d\nConfirmed movements inside the radius: %d, of them false moves: %d",

        .exclTitle: "ClickGuard · Excluded apps",
        .exclInfo: "ClickGuard does not filter movement in these apps. The app is taken from the click target, or from the active app when macOS does not report the target. The list is never filled in automatically.",
        .exclColApp: "App",
        .exclColID: "Bundle ID",
        .exclAdd: "Add app…",
        .exclRemove: "Remove",
        .exclNotInstalled: "(not installed)",
        .exclPrompt: "Exclude",
        .exclNoBundleID: "Could not read the bundle ID",
    ]

    // MARK: - Lithuanian

    static let lithuanian: [LKey: String] = [
        .statusActive: "Veikia",
        .statusPaused: "Pristabdyta",
        .statusNeedsAccess: "Reikia prieigos",
        .statusError: "Klaida",
        .detailNoAccess: "Filtravimas išjungtas: nėra „Pritaikymo neįgaliesiems“ (Accessibility) leidimo.",
        .detailSuspended: "macOS per minutę tris kartus išjungė filtrą. Įprasta įvestis veikia. Pasirinkite „Tęsti filtravimą“.",
        .detailTapFailed: "Nepavyko prijungti įvykių filtro. Patikrinkite, ar „Pritaikyme neįgaliesiems“ įjungta būtent ši ClickGuard.app, tada pasirinkite „Paleisti ClickGuard iš naujo“.",
        .detailTapDisabled: "Filtras sukurtas, bet macOS jį laiko išjungtą.",

        .menuStatusFmt: "ClickGuard · %@",
        .menuResume: "Tęsti filtravimą",
        .menuGrantAccess: "Suteikti prieigą…",
        .menuCheckAgain: "Tikrinti dar kartą",
        .menuRelaunch: "Paleisti ClickGuard iš naujo",
        .menuProtection: "Apsauga nuo atsitiktinio tempimo",
        .menuRadiusFmt: "Tolerancijos spindulys · %d tšk.",
        .menuIncrease: "Padidinti spindulį 1",
        .menuDecrease: "Sumažinti spindulį 1",
        .menuRadiusHint: "Jei kortelės vis dar trūkčioja, padidinkite 1.\nJei sunku pradėti žymėti tekstą, sumažinkite 1.",
        .menuResetRadius: "Grąžinti 4 tšk. spindulį",
        .menuTest: "Išbandyti spustelėjimą…",
        .menuExclusions: "Išimtys…",
        .menuLogin: "Paleisti prisijungus",
        .menuLoginPending: "Paleisti prisijungus (laukia patvirtinimo nustatymuose)",
        .menuLanguage: "Kalba",
        .menuQuit: "Išjungti ClickGuard",
        .radiusTooltip: "Atstumas darbalaukyje taškais (tšk.), ne fiziniais Retina pikseliais. Judesys laikant kairįjį mygtuką šiame spindulyje nuo paspaudimo vietos nelaikomas tempimu.",

        .accessTitle: "ClickGuard reikia „Pritaikymo neįgaliesiems“ prieigos",
        .accessBody: """
        Kad atmestų mažyčius pelės judesius tarp kairiojo mygtuko paspaudimo ir atleidimo, ClickGuard prijungia sisteminį pelės įvykių filtrą (Quartz Event Tap). macOS tai leidžia tik programoms, įtrauktoms į „Pritaikymo neįgaliesiems“ (Accessibility) sąrašą.

        ClickGuard neskaito klaviatūros, ekrano ir failų, nieko nesiunčia į tinklą ir nesaugo koordinačių.

        Toliau atsidarys Sistemos nustatymai → Privatumas ir saugumas → Pritaikymas neįgaliesiems. Įjunkite ClickGuard, grįžkite į meniu ir pasirinkite „Tikrinti dar kartą“.
        """,
        .buttonContinue: "Tęsti",
        .buttonCancel: "Atšaukti",

        .loginErrorTitle: "Nepavyko pakeisti paleidimo prisijungus",
        .loginErrorHint: "Patikrinkite Sistemos nustatymai → Bendra → Prisijungimo elementai.",
        .loginPendingTitle: "Paleidimas prisijungus laukia patvirtinimo",
        .loginPendingBody: "macOS prašo patvirtinti ClickGuard skiltyje Sistemos nustatymai → Bendra → Prisijungimo elementai. Kol nepatvirtinsite, programa nebus paleidžiama prisijungus.",
        .buttonOpenSettings: "Atidaryti nustatymus",
        .buttonLater: "Vėliau",

        .testTitle: "ClickGuard · Spustelėjimo bandymas",
        .testStatusFmt: "ClickGuard · %@ · spindulys %d tšk.",
        .modeOff: "Išjungta",
        .modeSuppress: "Slopinti tempimą",
        .modeCorrect: "Slopinti + taisyti atleidimą (eksp.)",
        .abButton: "A/B  (⌘B)",
        .testButton: "Bandomasis mygtukas",
        .buttonClicksFmt: "Mygtuko paspaudimų: %d",
        .testHint: "Spustelėkite kvadratą taip, kaip spaudžiate kortelę, ir kartais jį patempkite. Klaidingas poslinkis – kvadratas pasislinko, bet ne toliau nei spindulys. Tempimas – poslinkis toliau nei spindulys vienu paspaudimu.",
        .tabLabel: "Kortelė",
        .resetCounters: "Nunulinti skaitiklius",
        .sampleText: "Pažymėkite trumpą šio teksto fragmentą, dukart spustelėkite žodį, triskart – eilutę. Shift ir spustelėjimas išplečia žymėjimą. Patikrinkite, ar esant dabartiniam spinduliui žymėjimas prasideda be papildomų pastangų.",
        .diagCheckbox: "Filtro diagnostika (tik seanso suvestinės, laikomos atmintyje)",
        .diagNoTap: "Filtras neprijungtas (pristabdyta arba nėra prieigos): duomenų prieš filtrą nėra.",
        .diagSessionFmt: "Seansas: paspaudimų %d, atleidimų %d, tempimo įvykių %d, nuslopinta %d\napsaugotų spustelėjimų %d, tempimų %d, apeitų %d, pataisytų atleidimų %d",
        .diagLastFmt: "Paskutinis gestas prieš filtrą: tempimo įvykių %d, nuslopinta %d, didžiausias nuokrypis %.2f tšk., atleista už %.2f tšk.",
        .diagBypass: ", apeita",
        .diagUpCorrected: ", atleidimas pataisytas",
        .gestureNone: "Paskutinis gestas (AppKit): —",
        .gestureFmt: "Paskutinis gestas (AppKit): tempimo įvykių %d, didžiausias nuokrypis %.2f tšk., atleista už %.2f tšk., kvadratas pasislinko %.2f tšk. – %@",
        .kindClean: "švarus spustelėjimas",
        .kindFalse: "KLAIDINGAS POSLINKIS",
        .kindDrag: "tempimas",
        .countersFmt: "Švarūs spustelėjimai: %d   Klaidingi poslinkiai: %d   Tempimai: %d\nPatvirtintų judesių spindulio viduje: %d, iš jų klaidingų poslinkių: %d",

        .exclTitle: "ClickGuard · Išimtys",
        .exclInfo: "Šiose programose ClickGuard nefiltruoja judesio. Programa nustatoma pagal spustelėjimo tikslą, o jei macOS jo nepraneša – pagal aktyvią programą. Sąrašas niekada nepildomas automatiškai.",
        .exclColApp: "Programa",
        .exclColID: "Bundle ID",
        .exclAdd: "Pridėti programą…",
        .exclRemove: "Pašalinti",
        .exclNotInstalled: "(neįdiegta)",
        .exclPrompt: "Pridėti išimtį",
        .exclNoBundleID: "Nepavyko nustatyti bundle ID",
    ]

    // MARK: - Russian

    static let russian: [LKey: String] = [
        .statusActive: "Активен",
        .statusPaused: "Пауза",
        .statusNeedsAccess: "Нужен доступ",
        .statusError: "Ошибка",
        .detailNoAccess: "Фильтрация выключена: нет разрешения «Универсальный доступ».",
        .detailSuspended: "Система трижды за минуту отключила фильтр. Обычный ввод работает. Выберите «Возобновить фильтр».",
        .detailTapFailed: "Не удалось подключить фильтр событий. Проверьте, что в «Универсальном доступе» включён именно этот ClickGuard.app, и выберите «Перезапустить ClickGuard».",
        .detailTapDisabled: "Фильтр создан, но система держит его выключенным.",

        .menuStatusFmt: "ClickGuard · %@",
        .menuResume: "Возобновить фильтр",
        .menuGrantAccess: "Выдать доступ…",
        .menuCheckAgain: "Проверить снова",
        .menuRelaunch: "Перезапустить ClickGuard",
        .menuProtection: "Защита от случайного перетаскивания",
        .menuRadiusFmt: "Радиус допуска · %d пт",
        .menuIncrease: "Увеличить радиус на 1",
        .menuDecrease: "Уменьшить радиус на 1",
        .menuRadiusHint: "Если вкладки всё ещё дёргаются, увеличьте на 1.\nЕсли трудно начать выделение, уменьшите на 1.",
        .menuResetRadius: "Вернуть радиус 4 пт",
        .menuTest: "Проверить щелчок…",
        .menuExclusions: "Исключения…",
        .menuLogin: "Запускать при входе",
        .menuLoginPending: "Запускать при входе (ждёт одобрения в Настройках)",
        .menuLanguage: "Язык",
        .menuQuit: "Завершить ClickGuard",
        .radiusTooltip: "Расстояние на рабочем столе в пунктах (пт), не в физических пикселях Retina. Движение с зажатой левой кнопкой в пределах этого радиуса от точки нажатия не считается перетаскиванием.",

        .accessTitle: "ClickGuard нужен «Универсальный доступ»",
        .accessBody: """
        Чтобы отбрасывать крошечные движения мыши между нажатием и отпусканием левой кнопки, ClickGuard подключает системный фильтр событий мыши (Quartz Event Tap). macOS разрешает это только приложениям из списка «Универсальный доступ».

        ClickGuard не читает клавиатуру, экран и файлы, ничего не отправляет в сеть и не сохраняет координаты.

        Дальше откроются Системные настройки → Конфиденциальность и безопасность → Универсальный доступ. Включите ClickGuard, затем вернитесь в меню и выберите «Проверить снова».
        """,
        .buttonContinue: "Продолжить",
        .buttonCancel: "Отмена",

        .loginErrorTitle: "Не удалось изменить автозапуск",
        .loginErrorHint: "Проверьте «Системные настройки → Основные → Объекты входа».",
        .loginPendingTitle: "Автозапуск ждёт одобрения",
        .loginPendingBody: "macOS просит подтвердить ClickGuard в «Системные настройки → Основные → Объекты входа». До подтверждения приложение не будет запускаться при входе.",
        .buttonOpenSettings: "Открыть настройки",
        .buttonLater: "Позже",

        .testTitle: "ClickGuard · Проверить щелчок",
        .testStatusFmt: "ClickGuard · %@ · радиус %d пт",
        .modeOff: "Выключено",
        .modeSuppress: "Подавление drag",
        .modeCorrect: "Подавление + коррекция up (эксп.)",
        .abButton: "A/B  (⌘B)",
        .testButton: "Тестовая кнопка",
        .buttonClicksFmt: "Нажатий кнопки: %d",
        .testHint: "Щёлкайте по квадрату как по вкладке и иногда тяните его. Ложный сдвиг — квадрат сдвинулся, но не дальше радиуса. Перенос — сдвиг дальше радиуса за одно нажатие.",
        .tabLabel: "Вкладка",
        .resetCounters: "Сбросить счётчики",
        .sampleText: "Выделите короткий фрагмент этого текста, дважды щёлкните по слову, трижды — по строке. Shift-щелчок расширяет выделение. Проверьте, что выделение начинается без лишнего усилия при текущем радиусе.",
        .diagCheckbox: "Диагностика фильтра (только агрегаты за сеанс, в памяти)",
        .diagNoTap: "Фильтр не подключён (пауза или нет доступа): данных до фильтра нет.",
        .diagSessionFmt: "Сеанс: нажатий %d, отпусканий %d, drag на входе %d, подавлено %d\nзащищённых кликов %d, перетаскиваний %d, обходов %d, исправленных up %d",
        .diagLastFmt: "Последний жест до фильтра: drag %d, подавлено %d, макс. отклонение %.2f пт, up в %.2f пт",
        .diagBypass: ", обход",
        .diagUpCorrected: ", up исправлен",
        .gestureNone: "Последний жест (AppKit): —",
        .gestureFmt: "Последний жест (AppKit): drag-событий %d, макс. отклонение %.2f пт, отпускание в %.2f пт, квадрат сдвинут на %.2f пт — %@",
        .kindClean: "клик без сдвига",
        .kindFalse: "ЛОЖНЫЙ СДВИГ",
        .kindDrag: "перенос",
        .countersFmt: "Клики без сдвига: %d   Ложные сдвиги: %d   Переносы: %d\nПодтверждённых движений внутри зоны: %d, из них ложных сдвигов: %d",

        .exclTitle: "ClickGuard · Исключения",
        .exclInfo: "В этих приложениях ClickGuard не фильтрует движение. Приложение определяется по цели щелчка, а если система её не сообщает — по активному приложению. Список не заполняется автоматически.",
        .exclColApp: "Приложение",
        .exclColID: "Bundle ID",
        .exclAdd: "Добавить приложение…",
        .exclRemove: "Удалить",
        .exclNotInstalled: "(не установлено)",
        .exclPrompt: "Исключить",
        .exclNoBundleID: "Не удалось определить bundle ID",
    ]
}

/// Format specifiers in order (for tests): %d, %@, %.2f …
public func formatSpecifiers(in s: String) -> [String] {
    var result: [String] = []
    let chars = Array(s)
    var i = 0
    while i < chars.count {
        if chars[i] == "%" {
            var j = i + 1
            while j < chars.count, "0123456789.-+ #".contains(chars[j]) { j += 1 }
            if j < chars.count {
                if chars[j] != "%" { result.append(String(chars[i...j])) }
                i = j + 1
                continue
            }
        }
        i += 1
    }
    return result
}
