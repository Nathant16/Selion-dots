import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import "../../reusables"
import "../../"
import ".."
import "NotesFormat.js" as NotesFormat

Item {
    id: root

    property int requestedLayoutTemplate: 1
    property bool isActiveTab: typeof isCurrentTarget !== "undefined" ? isCurrentTarget : true
    readonly property bool widgetVisible: parent !== null && parent.visible !== undefined ? parent.visible : true
    readonly property bool christmasRunning: Festive.decorations && root.widgetVisible && root.isActiveTab
    property string nerdFont: ThemeBackend.iconFont
    property string safeActiveEdge: typeof activeEdge !== "undefined" ? activeEdge : "left"
    property real safeRestWidth: typeof restWidth !== "undefined" ? restWidth : 0
    property real safeRestLength: typeof restLength !== "undefined" ? restLength : 0

    property var customScaleFunc: null
    property bool dateFilterEnabled: false
    property bool showReminderButton: !dateFilterEnabled
    property int filterYear: 0
    property int filterMonth: 0
    property int filterDay: 0
    property bool allowSideDrawerExpansion: true
    property real compactEditorWidth: 0
    property real compactDrawerWidth: 0
    property string emptyStateTextOverride: ""

    readonly property bool stateLoaded: NoteReminders.stateLoaded
    property var interceptedShortcuts: isEditing ? ["Return", "Enter", "Left", "Right", "Up", "Down"] : []
    readonly property var contentField: (typeof contentLoader !== "undefined" && contentLoader) ? contentLoader.item : null
    property string editorSeed: ""
    readonly property real editorRadius: Math.min(ThemeBackend.borderRadius, s(24))
    readonly property real editorItemRadius: Math.max(s(8), editorRadius - s(8))
    readonly property bool hasTextInputFocus: (typeof nameInput !== "undefined" && nameInput.hasFocus) || (!!root.contentField && root.contentField.hasFocus)
    readonly property bool hasInputFocus: root.hasTextInputFocus || (root.showReminderButton && root.reminderPickerOpen && typeof reminderPicker !== "undefined" && reminderPicker.isTimeEditing)

    function unfocusInputs() {
        if (typeof nameInput !== "undefined" && typeof nameInput.releaseFocus === "function") {
            nameInput.releaseFocus();
        }
        if (root.contentField && typeof root.contentField.releaseFocus === "function") {
            root.contentField.releaseFocus();
        }
    }

    function handleEscape() {
        if (root.isEditing) {
            if (root.reminderPickerOpen && typeof reminderPicker !== "undefined" && !reminderPicker.isTimeEditing) {
                root.reminderPickerOpen = false;
                return true;
            }
            root.saveCurrentNote();
            return true;
        }
        if (root.selectedCount > 0) {
            root.clearSelection();
            return true;
        }
        return false;
    }

    function setEditorContent(text) {
        root.editorSeed = text;
        if (root.contentField) {
            root.contentField.text = text;
        }
    }

    function s(val) {
        if (typeof customScaleFunc === "function") return customScaleFunc(val);
        if (typeof scaleFunc === "function") return scaleFunc(val);
        return (typeof Scaler !== "undefined" && Scaler.s) ? Scaler.s(val) : val;
    }

    property real baseW: s(460)
    property real baseL: s(430)
    property real reminderDrawerWidth: s(310)
    property real reminderDrawerGap: s(8)
    readonly property bool overlayDrawerMode: !root.allowSideDrawerExpansion && root.width > 0 && root.width < root.s(520)
    readonly property real effectiveDrawerWidth: (root.compactDrawerWidth > 0 && !root.overlayDrawerMode) ? root.compactDrawerWidth : root.reminderDrawerWidth
    readonly property real baseEditorWidth: Math.max(0, root.baseW - root.s(20))
    readonly property real editorFixedWidth: {
        if (!root.allowSideDrawerExpansion) {
            if (!root.reminderPickerOpen || root.overlayDrawerMode) {
                return Math.max(0, (root.width > 0 ? root.width : root.baseW) - root.s(16));
            }
            if (root.compactEditorWidth > 0) {
                return root.compactEditorWidth;
            }
        }
        return root.baseEditorWidth;
    }
    readonly property real reminderExpansionAmount: (root.allowSideDrawerExpansion && root.isEditing && root.reminderPickerOpen) ? (root.effectiveDrawerWidth + root.reminderDrawerGap) : 0

    property real preferredWidth: (root.safeActiveEdge === "bottom" || root.safeActiveEdge === "top") ? baseL + 50 : (baseW + reminderExpansionAmount)
    property real preferredExtraLength: (root.safeActiveEdge === "bottom" || root.safeActiveEdge === "top") ? (baseW + reminderExpansionAmount) : baseL

    property real counterRotation: {
        if (root.safeActiveEdge === "right") return 180;
        if (root.safeActiveEdge === "bottom") return 90;
        if (root.safeActiveEdge === "top") return -90;
        return 0;
    }

    readonly property bool alongBar: root.counterRotation % 180 !== 0
    readonly property real frameWidth: Math.max(orientedRoot.width, root.alongBar ? root.safeRestLength : root.safeRestWidth)
    readonly property real frameAlign: root.alongBar ? 0.5 : (root.counterRotation === 180 ? 1 : 0)

    function alpha(color, a) { return Qt.rgba(color.r, color.g, color.b, a); }

    function getStorageDir() {
        return Caching.getStateDir("quickactions");
    }

    readonly property var notesList: NoteReminders.notesList
    property var selectedIds: ({})
    property int selectedCount: 0

    property bool isEditing: false
    property string editingNoteId: ""
    property real editingUpdatedAt: 0
    property bool editingNotePinned: false
    property real editingRemindAt: 0
    property bool editingReminded: false
    property bool editingReminderDirty: false
    property bool _autoAnchoredNewDraft: false
    property bool reminderPickerOpen: false
    property bool isMarkdownPreview: false
    onIsMarkdownPreviewChanged: {
        if (isMarkdownPreview && typeof previewFlickable !== "undefined" && previewFlickable) {
            previewFlickable.contentY = 0;
        }
    }

    Connections {
        target: NoteReminders
        function onNotesChanged() {
            if (!root.isEditing || root.editingReminderDirty || !root.editingNoteId) return;
            let list = NoteReminders.notesList || [];
            for (let i = 0; i < list.length; i++) {
                let n = list[i];
                if (n && n.id === root.editingNoteId) {
                    if (Number(n.remindAt || 0) === Number(root.editingRemindAt || 0)) {
                        root.editingReminded = Boolean(n.reminded);
                    }
                    break;
                }
            }
        }
    }

    onIsActiveTabChanged: {
        if (!isActiveTab && root.reminderPickerOpen) {
            root.reminderPickerOpen = false;
        }
    }

    onReminderPickerOpenChanged: {
        if (!root.showReminderButton && root.reminderPickerOpen) {
            root.reminderPickerOpen = false;
        }
    }

    readonly property bool areSelectedNotesPinned: {
        let keys = Object.keys(root.selectedIds);
        if (keys.length === 0) return false;
        for (let i = 0; i < root.notesList.length; i++) {
            let n = root.notesList[i];
            if (root.selectedIds[n.id] && !n.pinned) {
                return false;
            }
        }
        return true;
    }

    readonly property var displayNotesList: {
        let dummy = I18n.currentLang;
        let raw = root.notesList || [];
        if (root.dateFilterEnabled) {
            let filtered = NotesFormat.notesForDate(raw, root.filterYear, root.filterMonth, root.filterDay);
            let out = [];
            for (let i = 0; i < filtered.length; i++) {
                let copy = Object.assign({}, filtered[i]);
                copy.sectionCategory = "";
                out.push(copy);
            }
            return out;
        }
        let hasPinned = false;
        for (let i = 0; i < raw.length; i++) {
            if (raw[i].pinned) {
                hasPinned = true;
                break;
            }
        }
        let pinnedLabel = I18n.t("quickactions.notes.pinned");
        if (pinnedLabel === "quickactions.notes.pinned") {
            pinnedLabel = I18n.t("clipboard.pinned");
            if (pinnedLabel === "clipboard.pinned") pinnedLabel = "Pinned";
        }
        let recentLabel = I18n.t("quickactions.notes.recent");
        if (recentLabel === "quickactions.notes.recent") {
            recentLabel = I18n.t("clipboard.recent");
            if (recentLabel === "clipboard.recent") recentLabel = "Recent";
        }

        let pinned = [];
        let unpinned = [];
        for (let i = 0; i < raw.length; i++) {
            let item = raw[i];
            let copy = Object.assign({}, item);
            copy.sectionCategory = hasPinned ? (item.pinned ? pinnedLabel : recentLabel) : "";
            if (item.pinned) {
                pinned.push(copy);
            } else {
                unpinned.push(copy);
            }
        }
        return pinned.concat(unpinned);
    }

    property real expandProgress: 0.0
    property bool isDraggingV: false
    Behavior on expandProgress {
        enabled: !root.isDraggingV
        NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
    }

    onExpandProgressChanged: {
        if (expandProgress <= 0.001 && isEditing && !isDraggingV) {
            isEditing = false;
            isMarkdownPreview = false;
            editingNoteId = "";
            editorSeed = "";
            reminderPickerOpen = false;
            editingRemindAt = 0;
            editingReminded = false;
            editingReminderDirty = false;
            _autoAnchoredNewDraft = false;
        }
    }

    property real currentTimeTicker: 0
    Timer {
        interval: 10000
        running: root.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: root.currentTimeTicker = Date.now()
    }

    function formatRelativeTime(timestamp) {
        let fmt = (Config.rawSettings && Config.rawSettings.bar && Config.rawSettings.bar.time && Config.rawSettings.bar.time.format !== undefined) ? Config.rawSettings.bar.time.format : "HH:mm";
        return NotesFormat.formatRelativeTime(timestamp, I18n, fmt);
    }

    function formatPreciseTime(timestamp) {
        return NotesFormat.formatPreciseTime(timestamp);
    }

    function formatReminderSchedule(timestamp) {
        let _lang = typeof I18n !== "undefined" ? I18n.currentLang : "";
        let fmt = (typeof DateTime !== "undefined" && DateTime.timeFormat)
            ? DateTime.timeFormat
            : ((typeof Config !== "undefined" && Config.rawSettings && Config.rawSettings.bar && Config.rawSettings.bar.time && Config.rawSettings.bar.time.format !== undefined) ? Config.rawSettings.bar.time.format : "HH:mm");
        return NotesFormat.formatReminderSchedule(timestamp, I18n, fmt, new Date(root.currentTimeTicker || Date.now()));
    }

    function isSelected(id) {
        return !!root.selectedIds[id];
    }

    function toggleSelection(id) {
        let copy = Object.assign({}, root.selectedIds);
        if (copy[id]) {
            delete copy[id];
        } else {
            copy[id] = true;
        }
        root.selectedIds = copy;
        root.selectedCount = Object.keys(copy).length;
    }

    function clearSelection() {
        root.selectedIds = ({});
        root.selectedCount = 0;
    }

    function deleteSelectedNotes() {
        NoteReminders.deleteNotesByIds(root.selectedIds);
        root.clearSelection();
    }

    function togglePinSelectedNotes() {
        NoteReminders.togglePinByIds(root.selectedIds, !root.areSelectedNotesPinned);
        root.clearSelection();
    }

    function createNewNote() {
        root.clearSelection();
        let newId = "note_" + Date.now();
        root.editingNoteId = newId;
        root.editingUpdatedAt = Date.now();
        root.editingNotePinned = false;
        if (root.dateFilterEnabled && root.filterYear > 0) {
            let step = (typeof reminderPicker !== "undefined" && reminderPicker.reminderMinuteStep) ? reminderPicker.reminderMinuteStep : 5;
            let def = NotesFormat.defaultRemindAtForDate(root.filterYear, root.filterMonth, root.filterDay, new Date(), step);
            root.editingRemindAt = def.remindAt;
            root.editingReminded = def.reminded;
            root.editingReminderDirty = true;
            root._autoAnchoredNewDraft = true;
        } else {
            root.editingRemindAt = 0;
            root.editingReminded = false;
            root.editingReminderDirty = false;
            root._autoAnchoredNewDraft = false;
        }
        root.reminderPickerOpen = false;
        if (typeof reminderPicker !== "undefined") reminderPicker.syncFromRemindAt(root.editingRemindAt);
        nameInput.text = "";
        root.setEditorContent("");
        root.isMarkdownPreview = false;
        root.isEditing = true;
        root.expandProgress = 1.0;
    }

    function loadNoteIntoEditor(noteItem) {
        root.editingNoteId = noteItem.id;
        root.editingUpdatedAt = noteItem.updatedAt || Date.now();
        root.editingNotePinned = Boolean(noteItem.pinned);
        root.editingRemindAt = Number(noteItem.remindAt || 0);
        root.editingReminded = Boolean(noteItem.reminded);
        root.editingReminderDirty = false;
        root._autoAnchoredNewDraft = false;
        root.reminderPickerOpen = false;
        if (typeof reminderPicker !== "undefined") reminderPicker.syncFromRemindAt(root.editingRemindAt);
        nameInput.text = noteItem.title || "";
        root.setEditorContent(noteItem.content || "");
        root.isMarkdownPreview = false;
        root.isEditing = true;
    }

    function flushPendingEdit() {
        if (root.isEditing) {
            root.saveCurrentNote();
        }
    }

    function resetViewImmediate() {
        root.clearSelection();
        root.unfocusInputs();
        root.isDraggingV = true;
        root.expandProgress = 0.0;
        root.isDraggingV = false;
        root.isEditing = false;
        root.isMarkdownPreview = false;
        root.editingNoteId = "";
        root.editorSeed = "";
        root.reminderPickerOpen = false;
        root.editingRemindAt = 0;
        root.editingReminded = false;
        root.editingReminderDirty = false;
        root._autoAnchoredNewDraft = false;
    }

    function openNote(noteItem) {
        if (root.selectedCount > 0) {
            root.toggleSelection(noteItem.id);
            return;
        }
        root.loadNoteIntoEditor(noteItem);
        root.expandProgress = 1.0;
    }

    function openNoteInPreview(noteItem) {
        if (!noteItem) return;
        root.clearSelection();
        root.loadNoteIntoEditor(noteItem);
        root.isMarkdownPreview = true;
        root.expandProgress = 1.0;
        if (typeof previewFlickable !== "undefined" && previewFlickable) {
            previewFlickable.contentY = 0;
        }
    }

    function setEditingDate(year, month, day) {
        if (year <= 0 || day <= 0) return;
        root.filterYear = year;
        root.filterMonth = month;
        root.filterDay = day;

        let hours = 12;
        let minutes = 0;
        let hadExistingTime = false;

        if (root.editingRemindAt > 0) {
            let prevDate = new Date(root.editingRemindAt);
            if (!isNaN(prevDate.getTime())) {
                hours = prevDate.getHours();
                minutes = prevDate.getMinutes();
                hadExistingTime = true;
            }
        }

        if (!hadExistingTime || root._autoAnchoredNewDraft) {
            let step = (typeof reminderPicker !== "undefined" && reminderPicker.reminderMinuteStep) ? reminderPicker.reminderMinuteStep : 5;
            let def = NotesFormat.defaultRemindAtForDate(year, month, day, new Date(), step);
            root.editingRemindAt = def.remindAt;
            root.editingReminded = def.reminded;
        } else {
            let targetDate = new Date(year, month, day, hours, minutes, 0, 0);
            let targetMs = targetDate.getTime();
            root.editingRemindAt = targetMs;
            root.editingReminded = (targetMs <= Date.now());
        }

        root._autoAnchoredNewDraft = false;
        root.editingReminderDirty = true;
        if (typeof reminderPicker !== "undefined") {
            reminderPicker.syncFromRemindAt(root.editingRemindAt);
        }
    }

    function saveCurrentNote() {
        if (!root.isEditing) return;
        if (typeof reminderPicker !== "undefined") {
            reminderPicker.commitPendingTime();
        }
        root.reminderPickerOpen = false;
        let t = nameInput.text.trim();
        let c = (root.contentField && root.contentField.text !== "") ? root.contentField.text : root.editorSeed;
        let id = root.editingNoteId;

        if (t === "" && c.trim() === "" && (root.editingRemindAt <= 0 || root._autoAnchoredNewDraft || root.dateFilterEnabled)) {
            let del = {};
            del[id] = true;
            NoteReminders.deleteNotesByIds(del);
            root.expandProgress = 0.0;
            return;
        }

        if (t === "") {
            let firstLine = c.trim().split("\n")[0];
            t = firstLine.length > 25 ? (firstLine.substring(0, 25) + "...") : firstLine;
            if (t === "") t = I18n.t("quickactions.notes.new_note_title");
        }

        let existingCreatedAt = 0;
        let existingRemindAt = 0;
        let existingReminded = false;
        for (let i = 0; i < root.notesList.length; i++) {
            if (root.notesList[i].id === id) {
                existingCreatedAt = root.notesList[i].createdAt || 0;
                existingRemindAt = Number(root.notesList[i].remindAt || 0);
                existingReminded = Boolean(root.notesList[i].reminded);
                break;
            }
        }

        let now = Date.now();
        let finalRemindAt = root.editingRemindAt > 0 ? root.editingRemindAt : 0;
        let finalReminded = finalRemindAt > 0
            ? (root.editingReminded || (!root.editingReminderDirty && finalRemindAt === existingRemindAt && existingReminded))
            : false;
        NoteReminders.upsertNote({
            id: id,
            title: t,
            content: c,
            pinned: root.editingNotePinned,
            remindAt: finalRemindAt,
            reminded: finalReminded,
            updatedAt: now,
            createdAt: existingCreatedAt || now
        });

        root.expandProgress = 0.0;
    }

    function markdownToHtml(md) {
        return NotesFormat.markdownToHtml(md);
    }

    Item {
        id: orientedRoot
        anchors.centerIn: parent
        width: (root.counterRotation % 180 !== 0) ? Math.max(0, parent.height) : Math.max(0, parent.width)
        height: (root.counterRotation % 180 !== 0) ? Math.max(0, parent.width) : Math.max(0, parent.height)
        rotation: root.counterRotation
        clip: true

        Rectangle {
            x: (parent.width - width) * root.frameAlign
            width: root.frameWidth
            height: parent.height
            color: "transparent"
            radius: ThemeBackend.borderRadius

            Item {
                id: mainListView
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                x: root.safeActiveEdge === "right" ? Math.max(0, parent.width - width) : 0
                width: root.allowSideDrawerExpansion ? Math.max(0, Math.min(parent.width, root.baseW)) : parent.width
                opacity: Math.max(0.0, 1.0 - root.expandProgress * 1.5)
                visible: opacity > 0.001

                Item {
                    id: listControlBar
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: (root.dateFilterEnabled && root.selectedCount > 0) ? 0 : root.s(42)
                    visible: height > 0
                    clip: true
                    opacity: (root.dateFilterEnabled && root.selectedCount > 0) ? 0.0 : 1.0
                    Behavior on height {
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: root.s(10)
                        anchors.rightMargin: root.s(10)
                        spacing: root.s(8)

                        Item {
                            id: addNoteSlot
                            visible: root.selectedCount === 0
                            Layout.fillWidth: true
                            implicitWidth: addNoteBtn.implicitWidth
                            implicitHeight: addNoteBtn.implicitHeight

                            Loader {
                                anchors.centerIn: addNoteBtn
                                z: 0
                                active: Festive.decorations
                                sourceComponent: Component {
                                    FloatingControlGlow {
                                        readonly property real cu: Math.max(0.5, addNoteBtn.height / 32)
                                        targetWidth: addNoteBtn.width
                                        targetHeight: addNoteBtn.height
                                        padX: 28 * cu
                                        padY: 18 * cu
                                        tintColor: addNoteBtn.isHoveredOrHighlighted
                                            ? Qt.tint(Festive.green, Qt.rgba(Festive.gold.r, Festive.gold.g, Festive.gold.b, 0.35))
                                            : Festive.green
                                        active: addNoteBtn.isHoveredOrHighlighted
                                        running: root.christmasRunning
                                        inactiveOpacity: 0.45
                                        peakAlpha: 0.36
                                        midAlpha: 0.16
                                    }
                                }
                            }

                            ClickButton {
                                id: addNoteBtn
                                anchors.fill: parent
                                z: 1
                                buttonText: I18n.t("quickactions.notes.add_note")
                                buttonIcon: "󰐕"
                                iconFont: root.nerdFont
                                iconFontSize: root.s(14)
                                textFontSize: root.s(12)
                                accentColor: Festive.decorations
                                    ? Qt.tint(ThemeBackend.surface0, Qt.rgba(Festive.green.r, Festive.green.g, Festive.green.b, 0.22))
                                    : ThemeBackend.surface0
                                bgOpacity: ThemeBackend.elementOpacity
                                textColor: ThemeBackend.text
                                cornerRadius: root.s(10)
                                implicitHeight: root.s(32)
                                onClicked: root.createNewNote()
                            }

                            Loader {
                                anchors.fill: addNoteBtn
                                z: 2
                                active: Festive.decorations
                                sourceComponent: Component {
                                    FloatingButtonChristmasDecor {
                                        anchors.fill: parent
                                        cornerRadius: addNoteBtn.cornerRadius
                                        outerOnLeft: I18n.rtl
                                    }
                                }
                            }
                        }

                        Text {
                            visible: !root.dateFilterEnabled && root.selectedCount > 0
                            text: {
                                let t = I18n.t("quickactions.notes.selected_count", { count: root.selectedCount });
                                return (t !== "quickactions.notes.selected_count") ? t : (root.selectedCount + " selected");
                            }
                            color: ThemeBackend.mauve
                            font.family: ThemeBackend.fontFamily
                            font.pixelSize: root.s(13)
                            font.bold: true
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            Layout.alignment: Qt.AlignVCenter
                        }

                        IconButton {
                            visible: !root.dateFilterEnabled && root.selectedCount > 0
                            size: root.s(32)
                            cornerRadius: root.s(8)
                            iconFont: root.nerdFont
                            iconFontSize: root.s(15)
                            buttonIcon: "󰐃"
                            textColor: root.areSelectedNotesPinned ? ThemeBackend.mauve : ThemeBackend.subtext0
                            accentColor: root.areSelectedNotesPinned ? root.alpha(ThemeBackend.mauve, 0.2) : ThemeBackend.surface0
                            bgOpacity: ThemeBackend.elementOpacity
                            Layout.alignment: Qt.AlignVCenter
                            onClicked: root.togglePinSelectedNotes()
                        }

                        CloseButton {
                            visible: !root.dateFilterEnabled && root.selectedCount > 0
                            size: root.s(32)
                            cornerRadius: root.s(8)
                            iconFont: root.nerdFont
                            iconFontSize: root.s(15)
                            textColor: ThemeBackend.subtext0
                            accentColor: ThemeBackend.surface0
                            bgOpacity: ThemeBackend.elementOpacity
                            Layout.alignment: Qt.AlignVCenter
                            onClicked: root.clearSelection()
                        }

                        IconButton {
                            visible: !root.dateFilterEnabled && root.selectedCount > 0
                            size: root.s(32)
                            cornerRadius: root.s(8)
                            iconFont: root.nerdFont
                            iconFontSize: root.s(15)
                            buttonIcon: "󰆴"
                            textColor: ThemeBackend.red
                            accentColor: root.alpha(ThemeBackend.red, 0.18)
                            bgOpacity: ThemeBackend.elementOpacity
                            Layout.alignment: Qt.AlignVCenter
                            onClicked: root.deleteSelectedNotes()
                        }
                    }
                }

                ListView {
                    id: notesListView
                    anchors.top: listControlBar.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.topMargin: root.s(4)
                    anchors.bottomMargin: root.s(6)
                    anchors.leftMargin: root.s(8)
                    anchors.rightMargin: root.s(2)
                    spacing: root.s(6)
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.displayNotesList

                    readonly property real cardRightInset: notesScrollBar.visible ? (notesScrollBar.width + root.s(4)) : root.s(6)

                    section.property: "sectionCategory"
                    section.criteria: ViewSection.FullString
                    section.delegate: Item {
                        width: ListView.view ? ListView.view.width : 0
                        height: (section && section !== "") ? root.s(22) : 0
                        visible: section && section !== ""

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: root.s(4)
                            anchors.verticalCenter: parent.verticalCenter
                            text: section
                            font.family: ThemeBackend.fontFamily
                            font.weight: Font.Bold
                            font.pixelSize: root.s(10.5)
                            color: ThemeBackend.subtext0
                            opacity: 0.85
                        }
                    }

                    HoverHandler {
                        id: listHover
                    }

                    ScrollBar.vertical: StyledScrollBar {
                        id: notesScrollBar
                        rootObj: root
                        hoveredActive: listHover.hovered
                        overflowPolicy: ScrollBar.AlwaysOn
                    }

                    delegate: Item {
                        id: noteDelegateWrapper
                        width: notesListView.width

                        readonly property bool isSelected: root && modelData ? root.isSelected(modelData.id) : false
                        readonly property bool isTargetNote: root.editingNoteId === modelData.id
                        readonly property real remindAtMs: Number((modelData && modelData.remindAt) || 0)
                        readonly property bool hasReminder: remindAtMs > 0
                        readonly property bool isReminderFired: hasReminder && Boolean(modelData && modelData.reminded)
                        readonly property string snippetText: NotesFormat.listSnippet(modelData ? modelData.content : "")
                        readonly property bool hasContent: snippetText.length > 0
                        readonly property real baseRowHeight: hasReminder ? root.s(70) : root.s(54)
                        property real relativeUpdateTracker: root.currentTimeTicker

                        height: isTargetNote ? (baseRowHeight + (root.s(130) - baseRowHeight) * root.expandProgress) : baseRowHeight

                        scale: itemMouseArea.pressed ? 0.98 : 1.0
                        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

                        Rectangle {
                            id: noteItemCard
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.rightMargin: notesListView.cardRightInset
                            Behavior on anchors.rightMargin { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                            radius: ThemeBackend.borderRadius
                            readonly property color legacyColor: {
                                if (noteDelegateWrapper.isSelected) {
                                    return ThemeBackend.mauve;
                                }
                                return Qt.alpha(itemMouseArea.containsMouse ? Qt.lighter(ThemeBackend.surface1, 1.04) : ThemeBackend.surface1, ThemeBackend.elementOpacity);
                            }
                            color: noteGlass.active ? "transparent" : legacyColor
                            clip: true

                            GlassFill {
                                id: noteGlass
                                anchors.fill: parent
                                radius: parent.radius
                                tintColor: noteDelegateWrapper.isSelected ? ThemeBackend.mauve : ThemeBackend.surface1
                                tintAmount: noteDelegateWrapper.isSelected ? 0.5 : 0.3
                                press: itemMouseArea.pressed ? 0.8 : (itemMouseArea.containsMouse ? 0.2 : 0)
                                Behavior on press { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                            }

                            Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: root.s(12)
                                anchors.rightMargin: root.s(12)
                                spacing: root.s(10)

                                Item {
                                    id: noteIconArea
                                    Layout.preferredWidth: root.s(30)
                                    Layout.preferredHeight: root.s(30)
                                    Layout.alignment: Qt.AlignVCenter

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: root.s(8)
                                        color: noteDelegateWrapper.isSelected
                                            ? Qt.rgba(0, 0, 0, 0.15)
                                            : Qt.alpha(ThemeBackend.surface2, ThemeBackend.elementOpacity)

                                        Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }

                                        Text {
                                            anchors.centerIn: parent
                                            font.family: root.nerdFont
                                            font.pixelSize: root.s(14)
                                            color: (noteDelegateWrapper.isSelected && !noteGlass.active) ? ThemeBackend.crust : (noteDelegateWrapper.isSelected ? ThemeBackend.text : ThemeBackend.subtext0)
                                            text: "󰈙"

                                            Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: noteDelegateWrapper.hasReminder ? root.s(2) : root.s(1)

                                    Text {
                                        text: modelData.title || I18n.t("quickactions.notes.new_note_title")
                                        color: (noteDelegateWrapper.isSelected && !noteGlass.active) ? ThemeBackend.crust : ThemeBackend.text
                                        font.family: ThemeBackend.fontFamily
                                        font.pixelSize: root.s(12)
                                        font.weight: noteDelegateWrapper.isSelected ? Font.Bold : Font.Medium
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight

                                        Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                    }

                                    Text {
                                        visible: noteDelegateWrapper.hasContent
                                        text: noteDelegateWrapper.snippetText
                                        color: (noteDelegateWrapper.isSelected && !noteGlass.active) ? ThemeBackend.crust : (noteDelegateWrapper.isSelected ? ThemeBackend.text : ThemeBackend.subtext0)
                                        opacity: noteDelegateWrapper.isSelected ? 0.9 : 0.85
                                        font.family: ThemeBackend.fontFamily
                                        font.pixelSize: root.s(10)
                                        font.weight: Font.Normal
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight

                                        Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                    }

                                    Text {
                                        visible: noteDelegateWrapper.hasReminder
                                        text: {
                                            let _tick = noteDelegateWrapper.relativeUpdateTracker;
                                            return root.formatReminderSchedule(noteDelegateWrapper.remindAtMs);
                                        }
                                        color: {
                                            if (noteDelegateWrapper.isSelected && !noteGlass.active) return ThemeBackend.crust;
                                            if (noteDelegateWrapper.isSelected) return ThemeBackend.text;
                                            return noteDelegateWrapper.isReminderFired ? ThemeBackend.overlay0 : ThemeBackend.mauve;
                                        }
                                        opacity: noteDelegateWrapper.isReminderFired ? 0.72 : 0.95
                                        font.family: ThemeBackend.fontFamily
                                        font.pixelSize: root.s(10.5)
                                        font.weight: Font.Medium
                                        font.strikeout: noteDelegateWrapper.isReminderFired
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight

                                        Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                    }
                                }

                                RowLayout {
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: root.s(6)

                                    Text {
                                        visible: root.dateFilterEnabled && Boolean(modelData && modelData.pinned)
                                        text: "󰐃"
                                        font.family: root.nerdFont
                                        font.pixelSize: root.s(11.5)
                                        color: (noteDelegateWrapper.isSelected && !noteGlass.active)
                                            ? ThemeBackend.crust
                                            : (noteDelegateWrapper.isSelected ? ThemeBackend.text : ThemeBackend.mauve)
                                    }

                                    Text {
                                        text: root.formatRelativeTime(modelData.updatedAt)
                                        color: (noteDelegateWrapper.isSelected && !noteGlass.active) ? ThemeBackend.crust : (noteDelegateWrapper.isSelected ? ThemeBackend.text : ThemeBackend.subtext1)
                                        font.family: ThemeBackend.fontFamily
                                        font.pixelSize: root.s(10)

                                        Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                    }

                                    FlipIcon {
                                        id: noteExpandBtn
                                        size: root.s(26)
                                        cornerRadius: root.s(6)
                                        accentColor: ThemeBackend.surface2
                                        bgOpacity: ThemeBackend.elementOpacity
                                        iconColor: isHoveredOrHighlighted ? ThemeBackend.text : ThemeBackend.subtext1
                                        autoToggle: false
                                        flipped: isTargetNote && root.expandProgress > 0.5
                                        visible: root.selectedCount === 0
                                        onClicked: root.openNote(modelData)
                                    }
                                }
                            }

                            MouseArea {
                                id: itemMouseArea
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton

                                property real startY: 0
                                property bool draggingV: false

                                onPressed: mouse => {
                                    startY = mouse.y;
                                    draggingV = false;
                                    root.isDraggingV = false;
                                }

                                onPositionChanged: mouse => {
                                    if (!pressed) return;
                                    let dy = mouse.y - startY;
                                    if (!draggingV && dy > root.s(6)) {
                                        if (root.selectedCount === 0) {
                                            draggingV = true;
                                            root.isDraggingV = true;
                                            preventStealing = true;
                                            root.loadNoteIntoEditor(modelData);
                                        }
                                    }

                                    if (draggingV) {
                                        let prog = Math.max(0.0, Math.min(1.0, dy / root.s(90)));
                                        root.expandProgress = prog;
                                    }
                                }

                                onReleased: mouse => {
                                    preventStealing = false;
                                    if (draggingV) {
                                        root.isDraggingV = false;
                                        draggingV = false;
                                        if (root.expandProgress > 0.35) {
                                            root.expandProgress = 1.0;
                                        } else {
                                            root.expandProgress = 0.0;
                                        }
                                    } else {
                                        if (mouse.button === Qt.RightButton) {
                                            root.toggleSelection(modelData.id);
                                        } else {
                                            root.openNote(modelData);
                                        }
                                    }
                                }

                                onCanceled: {
                                    preventStealing = false;
                                    if (draggingV) {
                                        root.isDraggingV = false;
                                        draggingV = false;
                                        if (root.expandProgress > 0.35) {
                                            root.expandProgress = 1.0;
                                        } else {
                                            root.expandProgress = 0.0;
                                        }
                                    }
                                }

                                onPressAndHold: {
                                    if (!draggingV) {
                                        root.toggleSelection(modelData.id);
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    anchors.centerIn: parent
                    visible: root.displayNotesList.length === 0
                    width: Math.max(0, parent.width - root.s(40))
                    height: emptyCol.implicitHeight

                    ColumnLayout {
                        id: emptyCol
                        width: parent.width
                        anchors.centerIn: parent
                        spacing: root.s(10)

                        Text {
                            text: root.dateFilterEnabled ? "󰃭" : "󰈙"
                            font.family: root.nerdFont
                            font.pixelSize: root.s(36)
                            color: ThemeBackend.surface2
                            Layout.alignment: Qt.AlignHCenter
                        }

                        Text {
                            text: root.emptyStateTextOverride !== "" ? root.emptyStateTextOverride : I18n.t("quickactions.notes.no_notes")
                            color: ThemeBackend.subtext0
                            font.family: ThemeBackend.fontFamily
                            font.pixelSize: root.s(12)
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignHCenter
                        }
                    }
                }
            }

            Item {
                id: editorView
                anchors.fill: parent
                visible: root.expandProgress > 0.001
                opacity: Math.max(0.0, (root.expandProgress - 0.15) / 0.85)
                scale: 0.96 + 0.04 * root.expandProgress
                transform: Translate { y: root.s(25) * (1.0 - root.expandProgress) }

                readonly property bool expandLeftwards: root.safeActiveEdge === "right"

                Rectangle {
                    id: editorCard
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.topMargin: root.s(8)
                    anchors.bottomMargin: root.s(8)
                    x: editorView.expandLeftwards ? Math.max(root.s(8), parent.width - width - root.s(8)) : root.s(8)
                    width: Math.min(Math.max(0, parent.width - root.s(16)), root.editorFixedWidth)
                    Behavior on width {
                        enabled: !root.allowSideDrawerExpansion
                        NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                    }
                    color: editorGlass.active ? "transparent" : Qt.alpha(ThemeBackend.surface1, ThemeBackend.elementOpacity)
                    radius: root.editorRadius
                    clip: true

                    GlassFill {
                        id: editorGlass
                        anchors.fill: parent
                        radius: parent.radius
                        tintColor: ThemeBackend.surface1
                        tintAmount: 0.3
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: root.s(8)
                        spacing: root.s(8)

                        Item {
                            id: editorHeaderBar
                            Layout.fillWidth: true
                            Layout.preferredHeight: root.s(32)

                            RowLayout {
                                anchors.fill: parent
                                spacing: editorCard.width < root.s(370) ? root.s(5) : root.s(8)

                                CloseButton {
                                    id: closeBtn
                                    size: root.s(32)
                                    cornerRadius: root.editorItemRadius
                                    iconFont: root.nerdFont
                                    iconFontSize: root.s(15)
                                    textColor: ThemeBackend.text
                                    accentColor: ThemeBackend.surface2
                                    bgOpacity: ThemeBackend.elementOpacity
                                    Layout.alignment: Qt.AlignVCenter
                                    onClicked: root.saveCurrentNote()
                                }

                                Item {
                                    id: headerTitleArea
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: root.s(40)
                                    Layout.fillHeight: true

                                    ColumnLayout {
                                        id: headerTitleCol
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 0

                                        Text {
                                            text: root.isMarkdownPreview ? I18n.t("quickactions.notes.preview_note") : I18n.t("quickactions.notes.edit_note")
                                            color: ThemeBackend.text
                                            font.family: ThemeBackend.fontFamily
                                            font.pixelSize: root.s(12.5)
                                            font.bold: true
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: root.formatPreciseTime(root.editingUpdatedAt)
                                            color: ThemeBackend.subtext0
                                            font.family: ThemeBackend.fontFamily
                                            font.pixelSize: root.s(9.5)
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }
                                    }

                                    MouseArea {
                                        id: headerDragArea
                                        anchors.fill: parent
                                        hoverEnabled: true

                                        property real startY: 0
                                        property bool draggingV: false

                                        onPressed: mouse => {
                                            startY = mouse.y;
                                            draggingV = false;
                                            root.isDraggingV = false;
                                        }

                                        onPositionChanged: mouse => {
                                            if (!pressed) return;
                                            let dy = mouse.y - startY;
                                            if (!draggingV && dy > root.s(6)) {
                                                draggingV = true;
                                                root.isDraggingV = true;
                                                preventStealing = true;
                                            }
                                            if (draggingV) {
                                                let prog = Math.max(0.0, Math.min(1.0, 1.0 - (dy / root.s(90))));
                                                root.expandProgress = prog;
                                            }
                                        }

                                        onReleased: {
                                            preventStealing = false;
                                            if (draggingV) {
                                                root.isDraggingV = false;
                                                draggingV = false;
                                                if (root.expandProgress < 0.65) {
                                                    root.saveCurrentNote();
                                                } else {
                                                    root.expandProgress = 1.0;
                                                }
                                            }
                                        }

                                        onCanceled: {
                                            preventStealing = false;
                                            if (draggingV) {
                                                root.isDraggingV = false;
                                                draggingV = false;
                                                if (root.expandProgress < 0.65) {
                                                    root.saveCurrentNote();
                                                } else {
                                                    root.expandProgress = 1.0;
                                                }
                                            }
                                        }
                                    }
                                }

                                IconButton {
                                    id: pinBtn
                                    size: root.s(32)
                                    cornerRadius: root.editorItemRadius
                                    iconFont: root.nerdFont
                                    iconFontSize: root.s(15)
                                    buttonIcon: "󰐃"
                                    textColor: root.editingNotePinned ? ThemeBackend.mauve : ThemeBackend.subtext0
                                    accentColor: root.editingNotePinned ? root.alpha(ThemeBackend.mauve, 0.2) : ThemeBackend.surface2
                                    bgOpacity: ThemeBackend.elementOpacity
                                    Layout.alignment: Qt.AlignVCenter
                                    onClicked: {
                                        root.editingNotePinned = !root.editingNotePinned;
                                        root._autoAnchoredNewDraft = false;
                                    }
                                }

                                IconButton {
                                    id: reminderBtn
                                    visible: root.showReminderButton
                                    size: root.s(32)
                                    cornerRadius: root.s(8)
                                    iconFont: root.nerdFont
                                    iconFontSize: root.s(15)
                                    buttonIcon: "󰃭"
                                    textColor: (root.reminderPickerOpen || root.editingRemindAt > 0) ? ThemeBackend.mauve : ThemeBackend.subtext0
                                    accentColor: (root.reminderPickerOpen || root.editingRemindAt > 0) ? root.alpha(ThemeBackend.mauve, 0.2) : ThemeBackend.surface2
                                    bgOpacity: ThemeBackend.elementOpacity
                                    Layout.alignment: Qt.AlignVCenter
                                    onClicked: {
                                        root.reminderPickerOpen = !root.reminderPickerOpen;
                                    }
                                }

                                IconButton {
                                    id: markdownPreviewBtn
                                    size: root.s(32)
                                    cornerRadius: root.editorItemRadius
                                    iconFont: root.nerdFont
                                    iconFontSize: root.s(15)
                                    buttonIcon: root.isMarkdownPreview ? "󰈙" : "󰂺"
                                    textColor: root.isMarkdownPreview ? ThemeBackend.mauve : ThemeBackend.subtext0
                                    accentColor: root.isMarkdownPreview ? root.alpha(ThemeBackend.mauve, 0.2) : ThemeBackend.surface2
                                    bgOpacity: ThemeBackend.elementOpacity
                                    Layout.alignment: Qt.AlignVCenter
                                    onClicked: root.isMarkdownPreview = !root.isMarkdownPreview
                                }

                                ClickButton {
                                    id: saveBtn
                                    buttonText: I18n.t("quickactions.notes.save")
                                    buttonIcon: "󰄬"
                                    iconFont: root.nerdFont
                                    iconFontSize: root.s(13)
                                    textFontSize: root.s(12)
                                    accentColor: ThemeBackend.mauve
                                    bgOpacity: ThemeBackend.elementOpacity
                                    textColor: ThemeBackend.base
                                    cornerRadius: root.editorItemRadius
                                    implicitHeight: root.s(32)
                                    Layout.alignment: Qt.AlignVCenter
                                    onClicked: root.saveCurrentNote()
                                }
                            }
                        }

                        Item {
                            id: noteNameWrapper
                            Layout.fillWidth: true
                            Layout.preferredHeight: root.s(34)

                            Input {
                                id: nameInput
                                anchors.fill: parent
                                baseColor: ThemeBackend.surface0
                                bgOpacity: ThemeBackend.elementOpacity
                                textColor: ThemeBackend.text
                                placeholderText: I18n.t("quickactions.notes.title_placeholder")
                                cornerRadius: root.editorItemRadius
                                fontPixelSize: root.s(12)
                                leadingIcon: ""
                                showClearButton: true
                                visible: !root.isMarkdownPreview
                            }

                            Rectangle {
                                id: previewTitleBar
                                anchors.fill: parent
                                radius: root.editorItemRadius
                                color: Qt.alpha(ThemeBackend.surface0, ThemeBackend.elementOpacity)
                                visible: root.isMarkdownPreview

                                Text {
                                    anchors.fill: parent
                                    anchors.leftMargin: root.s(12)
                                    anchors.rightMargin: root.s(12)
                                    verticalAlignment: Text.AlignVCenter
                                    text: nameInput.text.trim().length > 0 ? nameInput.text.trim() : I18n.t("quickactions.notes.new_note_title")
                                    color: ThemeBackend.text
                                    font.family: ThemeBackend.fontFamily
                                    font.pixelSize: root.s(12.5)
                                    font.bold: true
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        Item {
                            id: editorContent
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            TapHandler {
                                enabled: !root.isMarkdownPreview
                                onPressedChanged: {
                                    if (pressed && root.contentField) {
                                        root.contentField.forceInputFocus();
                                    }
                                }
                                onTapped: {
                                    if (root.contentField) {
                                        root.contentField.forceInputFocus();
                                    }
                                }
                            }

                            Loader {
                                id: contentLoader
                                anchors.fill: parent
                                active: root.isEditing
                                visible: !root.isMarkdownPreview

                                sourceComponent: Input {
                                    anchors.fill: parent
                                    baseColor: ThemeBackend.surface0
                                    bgOpacity: ThemeBackend.elementOpacity
                                    textColor: ThemeBackend.text
                                    placeholderText: I18n.t("quickactions.notes.content_placeholder")
                                    cornerRadius: root.editorItemRadius
                                    fontPixelSize: root.s(12)
                                    multiLine: true
                                    leadingIcon: ""
                                    text: root.editorSeed
                                }
                            }

                            Rectangle {
                                id: previewContainer
                                anchors.fill: parent
                                color: Qt.alpha(ThemeBackend.surface0, ThemeBackend.elementOpacity)
                                radius: root.editorItemRadius
                                visible: root.isMarkdownPreview

                                Flickable {
                                    id: previewFlickable
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.topMargin: root.s(10)
                                    anchors.bottomMargin: root.s(10)
                                    anchors.leftMargin: root.s(10)
                                    anchors.rightMargin: previewScrollBar.visible ? root.s(3) : root.s(10)
                                    readonly property real scrollbarReserve: previewScrollBar.visible ? (previewScrollBar.width + root.s(6)) : 0
                                    contentWidth: width
                                    contentHeight: previewText.height
                                    boundsBehavior: Flickable.StopAtBounds
                                    clip: true

                                    HoverHandler {
                                        id: previewHover
                                    }

                                    ScrollBar.vertical: StyledScrollBar {
                                        id: previewScrollBar
                                        rootObj: root
                                        hoveredActive: previewHover.hovered
                                        overflowPolicy: ScrollBar.AlwaysOn
                                    }

                                    Text {
                                        id: previewText
                                        width: Math.max(0, previewFlickable.width - previewFlickable.scrollbarReserve)
                                        visible: root.isMarkdownPreview
                                        textFormat: Text.RichText
                                        text: root.isMarkdownPreview ? root.markdownToHtml((root.contentField && root.contentField.text !== "") ? root.contentField.text : root.editorSeed) : ""
                                        color: ThemeBackend.text
                                        font.family: ThemeBackend.fontFamily
                                        font.pixelSize: root.s(12)
                                        wrapMode: Text.WordWrap
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    id: reminderDrawerClip
                    y: root.overlayDrawerMode ? editorCard.y : root.s(8)
                    height: root.overlayDrawerMode ? editorCard.height : Math.max(0, parent.height - root.s(16))
                    x: {
                        if (root.overlayDrawerMode) return editorCard.x;
                        return editorView.expandLeftwards ? root.s(8) : (editorCard.x + editorCard.width + root.s(8));
                    }
                    property real sideDrawerReveal: (!root.overlayDrawerMode && (root.safeActiveEdge === "bottom" || root.safeActiveEdge === "top")) ? (root.reminderPickerOpen ? 1.0 : 0.0) : 1.0
                    Behavior on sideDrawerReveal {
                        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                    }
                    width: {
                        if (root.overlayDrawerMode) return editorCard.width;
                        let avail = Math.max(0, editorView.expandLeftwards
                            ? (editorCard.x - root.s(16))
                            : (parent.width - (editorCard.x + editorCard.width) - root.s(16)));
                        return Math.min(root.effectiveDrawerWidth, avail) * sideDrawerReveal;
                    }
                    property real overlayReveal: (root.overlayDrawerMode && root.reminderPickerOpen) ? 1.0 : 0.0
                    Behavior on overlayReveal {
                        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                    }
                    z: root.overlayDrawerMode ? 20 : 1
                    clip: true
                    visible: root.showReminderButton && (root.overlayDrawerMode ? (overlayReveal > 0.01) : (width > root.s(6)))
                    opacity: root.overlayDrawerMode
                        ? overlayReveal
                        : Math.max(0.0, Math.min(1.0, width / Math.max(1, root.effectiveDrawerWidth * 0.65)))
                    transform: Translate {
                        y: root.overlayDrawerMode ? root.s(16) * (1.0 - reminderDrawerClip.overlayReveal) : 0
                    }

                    NoteReminderPicker {
                        id: reminderPicker
                        width: root.overlayDrawerMode ? parent.width : root.effectiveDrawerWidth
                        x: editorView.expandLeftwards ? 0 : (parent.width - width)
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        scaleFunc: root.s
                        nerdFont: root.nerdFont
                        compactOverlayMode: root.overlayDrawerMode
                        drawerOpen: root.isEditing && root.reminderPickerOpen
                        remindAtMs: root.editingRemindAt
                        textInputFocused: root.hasTextInputFocus
                        onReminderChanged: function(newMs) {
                            root._autoAnchoredNewDraft = false;
                            root.editingReminderDirty = true;
                            root.editingRemindAt = newMs;
                            root.editingReminded = false;
                        }
                        onRequestCloseDrawer: root.reminderPickerOpen = false
                    }
                }
            }
        }
    }
}
