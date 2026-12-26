import AdAstraCore
import SwiftUI

struct SettingsScreen: View {
  private enum Field {
    case terms, shelf, help, policy
  }

  private enum Page {
    case help, policy
  }

  let model: AppModel
  @FocusState private var focus: Field?
  @State private var page: Page?
  private let assistive = AssistiveState.shared

  private static let rowGap: CGFloat = 32

  private var preferences: Preferences { model.services.preferences }

  var body: some View {
    ZStack(alignment: .topLeading) {
      Palette.nearBlack.ignoresSafeArea()
      switch page {
      case .help: HelpPage()
      case .policy: PrivacyPolicyView()
      case nil:
        CountdownPicture(video: backdrop, look: .settings)
        column
      }
      SettingsNotice(model: model)
    }
    .defaultFocus($focus, .terms)
    .onExitCommand(perform: back)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("settings")
  }

  private var backdrop: Video? {
    model.services.catalog.state.catalog.flatMap {
      GalleryRules.row(in: $0, filters: preferences.filters, now: model.services.time.now).first
    }
  }

  private var column: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        Text(SettingsText.title)
          .typeStyle(.display)
          .foregroundStyle(Palette.coolWhite)
          .accessibilityAddTraits(.isHeader)
        switchRow(
          SettingsText.spaceflightTerms, help: SettingsText.spaceflightTermsHelp, setting: \.spaceflightTerms,
          field: .terms, identifier: "spaceflightTerms"
        )
        shelfRow
        pageRow(SettingsText.help, page: .help, field: .help, identifier: "helpRow")
          .padding(.top, Self.rowGap)
        Text(SettingsText.statement)
          .typeStyle(.body)
          .foregroundStyle(supporting)
          .padding(.top, 40)
          .accessibilityIdentifier("settingsStatement")
        Text(SettingsText.maker)
          .typeStyle(.body)
          .foregroundStyle(supporting)
          .padding(.top, 28)
          .accessibilityIdentifier("settingsMaker")
        pageRow(SettingsText.policy, page: .policy, field: .policy, identifier: "privacyPolicyRow")
          .padding(.top, 56)
      }
      .frame(maxWidth: SettingsRowStyle.width, alignment: .leading)
      .padding(.bottom, 60)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .scrollBounceBehavior(.basedOnSize)
  }

  private func pageRow(_ title: String, page: Page, field: Field, identifier: String) -> some View {
    Button { self.page = page } label: { SettingsRowLabel(title: title) }
      .buttonStyle(SettingsRowStyle())
      .focused($focus, equals: field)
      .accessibilityLabel(title)
      .accessibilityIdentifier(identifier)
  }

  private func switchRow(
    _ title: String, help: String, setting: ReferenceWritableKeyPath<Preferences, Bool>, field: Field,
    identifier: String
  ) -> some View {
    let isOn = preferences[keyPath: setting]
    return VStack(alignment: .leading, spacing: 0) {
      valueRow(
        title, value: isOn ? "On" : "Off", field: field, identifier: identifier,
        action: { preferences[keyPath: setting].toggle() }
      )
      .accessibilityValue(isOn ? "on" : "off")
      .accessibilityAddTraits(.isToggle)
      helpLine(help)
    }
    .padding(.top, Self.rowGap)
  }

  private func helpLine(_ help: String) -> some View {
    Text(help)
      .typeStyle(.small)
      .foregroundStyle(supporting)
      .padding(.horizontal, 36)
      .padding(.top, 14)
  }

  private var shelfRow: some View {
    let isCards = preferences.shelfStyle == .cards
    let value = isCards ? SettingsText.cards : SettingsText.fullScreen
    return VStack(alignment: .leading, spacing: 0) {
      valueRow(
        SettingsText.topShelf, value: value, field: .shelf, identifier: "topShelfStyle",
        action: { model.setShelfStyle(isCards ? .fullScreen : .cards) }
      )
      .accessibilityValue(value)
      helpLine(SettingsText.topShelfHelp)
    }
    .padding(.top, Self.rowGap)
  }

  private func valueRow(
    _ title: String, value: String, field: Field, identifier: String, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) { SettingsRowLabel(title: title, value: value) }
      .buttonStyle(SettingsRowStyle())
      .focused($focus, equals: field)
      .accessibilityLabel(title)
      .accessibilityIdentifier(identifier)
  }

  private var supporting: Color {
    Palette.text(.supporting, increaseContrast: assistive.increaseContrast)
  }

  private func back() {
    guard let page else { return model.handle(.gallery(focus: .settings)) }
    self.page = nil
    focus = page == .help ? .help : .policy
  }
}
