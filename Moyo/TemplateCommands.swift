import MoyoKit
import SwiftUI

/// View > Template: the five templates with ⌘1 to ⌘5. The current one is checked.
struct TemplateCommands: Commands {
    var model: AppModel

    var body: some Commands {
        CommandGroup(before: .toolbar) {
            TemplateMenu(model: model)
            Divider()
        }
    }
}

/// The Template submenu: in View and in the menu bar item.
struct TemplateMenu: View {
    var model: AppModel

    var body: some View {
        Menu("Template") {
            ForEach(Array(PatternTemplate.allCases.enumerated()), id: \.element) { index, template in
                Toggle(template.title, isOn: Binding(
                    get: { model.template == template },
                    set: { if $0 { model.template = template } }))
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
        }
    }
}

/// The Template pop-up in the Moyo window's toolbar.
struct TemplatePicker: View {
    @Bindable var model: AppModel

    var body: some View {
        Picker("Template", selection: $model.template) {
            ForEach(PatternTemplate.allCases) { template in
                Text(template.title).tag(template)
            }
        }
        .pickerStyle(.menu)
        .help("Choose the pattern's template")
    }
}
