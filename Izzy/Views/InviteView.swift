import StoreKit
import SwiftUI
import UIKit

/// Invite friends: the learner's own code to send, what friends who buy Izzy Pro bring them, and a
/// field for a code someone sent them. Everything bought here is bought in the App Store through an
/// offer code on Izzy Pro; this screen only hands the code to the App Store.
struct InviteView: View {
    /// Where this was opened from: Settings, the purchase screen or an invitation link.
    var from = "settings"
    /// Presented on its own as a sheet, rather than pushed onto a navigation stack that has its own way back.
    var showsDone = false

    @Environment(ReferralCenter.self) private var referrals
    @Environment(PurchaseStore.self) private var purchases
    @Environment(LearningStore.self) private var store
    @Environment(\.appAccent) private var accent
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @State private var entry = ""
    @State private var outcome: ReferralRedemption?
    @State private var copied = false
    @State private var redeemSheet = false
    private var japanese: Bool { store.data.meaningLanguage == .japanese }
    private var priceText: String? { referrals.friendPriceText }
    /// "友達価格（¥1,200）" or "the friend price (¥1,200)", without the figure while it is unknown.
    private var friendPrice: String {
        if let priceText { return japanese ? "友達価格（\(priceText)）" : "the friend price (\(priceText))" }
        return japanese ? "友達価格" : "the friend price"
    }

    var body: some View {
        PaperPage {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                Text(japanese ? "友達を招待" : "Invite friends").font(Typography.phrase)
                if let status = referrals.status {
                    ownCode(status)
                    rewards(status)
                } else if referrals.isWorking {
                    SwiftUI.ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        problemText.font(.subheadline).foregroundStyle(Palette.secondary)
                        SecondaryButton(title: japanese ? "もう一度読み込む" : "Try again", identifier: "inviteRetry") {
                            Task { await referrals.refresh() }
                        }
                    }
                }
                enterCode
                Text(japanese
                     ? "招待の確認には、AppleがIzzyを入手したApple Accountごとに発行する番号を使います。開発者のサーバー（izzy.unvalley.me）には、元に戻せない形に変えて保存します。"
                     : "Invitations are checked with the number Apple issues for each Apple Account that gets Izzy. The developer's server (izzy.unvalley.me) keeps it only in a form that can't be turned back.")
                    .font(.caption).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsDone { ToolbarItem(placement: .confirmationAction) { Button(japanese ? "閉じる" : "Done") { dismiss() } } }
        }
        .modifier(OfferCodeSheet(isPresented: $redeemSheet))
        .task {
            if let code = referrals.pendingCode { entry = ReferralCode.display(code) }
            Analytics.shared.record(.inviteOpened, ["from": from])
            await referrals.refresh()
        }
    }

    // MARK: The learner's own code

    private func ownCode(_ status: ReferralStatus) -> some View {
        let link = ReferralCode.link(status.code)
        return VStack(alignment: .leading, spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(japanese ? "あなたの招待コード" : "Your invitation code")
                    .font(Typography.metadata).foregroundStyle(Palette.secondary)
                Text(verbatim: ReferralCode.display(status.code))
                    .font(.system(.title, design: .monospaced).weight(.semibold)).tracking(2)
                    .textSelection(.enabled).accessibilityIdentifier("inviteCode")
            }
            Text(japanese ? "友達はこのコードで、Izzy\u{A0}Proを\(friendPrice)で購入できます。"
                 : "With this code, friends can buy Izzy\u{A0}Pro at \(friendPrice).")
                .font(.subheadline).fixedSize(horizontal: false, vertical: true)
            ShareLink(item: link, message: Text(shareMessage)) {
                SecondaryButtonLabel(title: japanese ? "招待リンクを送る" : "Send an invitation link", symbol: "square.and.arrow.up")
            }.buttonStyle(PressStyle()).accessibilityIdentifier("inviteShare")
                .simultaneousGesture(TapGesture().onEnded { Analytics.shared.record(.inviteShared) })
            Button(copied ? (japanese ? "コピーしました" : "Copied") : (japanese ? "コードをコピー" : "Copy the code")) {
                UIPasteboard.general.string = ReferralCode.display(status.code)
                copied = true
            }.font(Typography.control).frame(minHeight: 44).buttonStyle(PressStyle())
                .accessibilityIdentifier("inviteCopy")
        }.padding(Spacing.lg).frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.large))
    }

    private var shareMessage: String {
        japanese ? "Izzyで句動詞とイディオムを覚えています。このリンクの招待コードで、Izzy Proを\(friendPrice)で購入できます。"
            : "I'm learning phrasal verbs and idioms with Izzy. With the invitation code in this link, you can buy Izzy Pro at \(friendPrice)."
    }

    // MARK: What friends bring

    private func rewards(_ status: ReferralStatus) -> some View {
        let owned = purchases.isPurchased
        return VStack(alignment: .leading, spacing: Spacing.md) {
            SectionTitle(title: japanese ? "Izzy Proを購入した友達" : "Friends who bought Izzy Pro",
                         trailing: japanese ? "\(status.friends.formatted())人" : status.friends.formatted())
            if !owned {
                if status.invitedBy != nil {
                    milestone(reached: true, japanese ? "招待コードの入力で、あなたも\(friendPrice)に" : "You entered a code: \(friendPrice) is yours")
                } else {
                    milestone(reached: status.friendOffer,
                              japanese ? "\(status.friendPriceAt.formatted())人で、あなたも\(friendPrice)に"
                                       : "\(status.friendPriceAt.formatted()) friend: \(friendPrice) for you too")
                }
            }
            milestone(reached: status.freeOffer,
                      owned ? (japanese ? "\(status.freeAt.formatted())人で、Izzy Proを贈れるコードを1つ" : "\(status.freeAt.formatted()) friends: a code to give Izzy Pro to someone")
                            : (japanese ? "\(status.freeAt.formatted())人で、Izzy Proを無料で" : "\(status.freeAt.formatted()) friends: Izzy Pro, free"))
            if !owned, status.friendOffer, !status.freeOffer {
                if status.friendCodeExpired {
                    lapsed
                } else {
                    PrimaryButton(title: japanese ? "\(friendPrice)で購入する" : "Buy at \(friendPrice)", symbol: "arrow.up.right") {
                        Task { await redeem(.friend) }
                    }.disabled(referrals.isWorking).accessibilityIdentifier("inviteBuyFriendPrice")
                }
            }
            if status.freeOffer {
                if owned {
                    gift(status)
                } else if status.freeCodeExpired {
                    lapsed
                } else {
                    PrimaryButton(title: japanese ? "Izzy Proを受け取る" : "Get Izzy Pro", symbol: "arrow.up.right") {
                        Task { await redeem(.free) }
                    }.disabled(referrals.isWorking).accessibilityIdentifier("inviteClaim")
                }
            }
            if referrals.problem != nil { problemText.font(.subheadline).foregroundStyle(Palette.secondary) }
            Text(japanese ? "コードはApp Storeで使います。購入とお支払いはAppleが行います。"
                 : "Codes are used in the App Store, and Apple handles the purchase.")
                .font(.caption).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func milestone(reached: Bool, _ text: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: reached ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(reached ? accent.color : Palette.secondary)
        }.font(.subheadline)
            .accessibilityValue(reached ? Text(japanese ? "達成" : "Reached") : Text(""))
    }

    private var lapsed: some View {
        Text(japanese ? "お渡ししたコードは有効期限が切れました。" : "The code you were given has expired.")
            .font(.subheadline).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
    }

    /// A learner who owns Izzy Pro receives a code they can pass on rather than redeem. A code they asked
    /// for before they owned it was theirs to redeem, so it is not offered as a gift.
    @ViewBuilder private func gift(_ status: ReferralStatus) -> some View {
        if status.freeCode == nil {
            PrimaryButton(title: japanese ? "贈るためのコードを受け取る" : "Get a code to give", symbol: "gift") {
                Task { _ = await referrals.offerCode(.free, for: .gift) }
            }.disabled(referrals.isWorking).accessibilityIdentifier("inviteClaim")
        } else if status.freeCodeFor == .gift, status.freeCodeExpired {
            lapsed
        } else if status.freeCodeFor == .gift, let code = status.freeCode, let url = OfferCodeRedemption.url(code: code) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text(verbatim: code).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                ShareLink(item: url, message: Text(japanese ? "Izzy Proを贈ります。このリンクからApp Storeで受け取れます。" : "Here's Izzy Pro for you. Redeem it in the App Store with this link.")) {
                    SecondaryButtonLabel(title: japanese ? "Izzy Proを贈る" : "Give Izzy Pro", symbol: "gift")
                }.buttonStyle(PressStyle()).accessibilityIdentifier("inviteGift")
            }
        }
    }

    private func redeem(_ kind: ReferralOfferKind) async {
        switch await referrals.route(kind) {
        case .appStore(let url): openURL(url)
        case .redeemSheet: redeemSheet = true
        case nil: break
        }
    }

    // MARK: A code someone sent

    @ViewBuilder private var enterCode: some View {
        if let invitedBy = referrals.status?.invitedBy {
            Label(japanese ? "招待コード \(ReferralCode.display(invitedBy)) を入力済みです" : "You entered the invitation code \(ReferralCode.display(invitedBy))",
                  systemImage: "checkmark.circle")
                .font(.subheadline).foregroundStyle(Palette.secondary).accessibilityIdentifier("inviteEntered")
        } else {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                SectionTitle(title: japanese ? "招待コードをお持ちの方" : "Have an invitation code?")
                HStack(spacing: Spacing.sm) {
                    TextField(text: $entry, prompt: Text(verbatim: "XXXX-XXXX")) { Text(japanese ? "招待コード" : "Invitation code") }
                        .font(.system(.body, design: .monospaced))
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .submitLabel(.done).onSubmit { apply() }
                        .padding(.horizontal, Spacing.md).frame(minHeight: 44)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.small))
                        .accessibilityIdentifier("inviteEntry")
                    PasteButton(payloadType: String.self) { strings in
                        Task { @MainActor in entry = strings.first ?? "" }
                    }.labelStyle(.iconOnly).buttonBorderShape(.roundedRectangle(radius: Radius.small))
                }
                SecondaryButton(title: japanese ? "コードを使う" : "Use this code", identifier: "inviteApply") { apply() }
                    .disabled(ReferralCode.normalize(entry) == nil || referrals.isWorking)
                if let outcome { outcomeText(outcome).font(.subheadline).foregroundStyle(Palette.secondary).accessibilityIdentifier("inviteOutcome") }
            }
        }
    }

    private func apply() {
        guard ReferralCode.normalize(entry) != nil else { return }
        Task {
            let result = await referrals.redeem(entry)
            outcome = result
            Analytics.shared.record(.inviteRedeemed, ["result": analyticsName(result)])
        }
    }

    private func analyticsName(_ result: ReferralRedemption) -> String {
        switch result {
        case .accepted: "accepted"
        case .alreadyInvited: "already"
        case .ownCode: "own"
        case .unknownCode: "unknown"
        case .failed: "failed"
        }
    }

    private func outcomeText(_ outcome: ReferralRedemption) -> Text {
        switch outcome {
        case .accepted: Text(japanese ? "コードを使いました。Izzy\u{A0}Proを\(friendPrice)で購入できます。" : "Done. You can buy Izzy\u{A0}Pro at \(friendPrice).")
        case .alreadyInvited(let code): Text(japanese ? "このApple Accountでは、招待コード \(ReferralCode.display(code)) をすでに使っています。" : "This Apple Account already used the invitation code \(ReferralCode.display(code)).")
        case .ownCode: Text(japanese ? "自分の招待コードは使えません。" : "You can't use your own invitation code.")
        case .unknownCode: Text(japanese ? "このコードは見つかりませんでした。送ってくれた友達に確認してください。" : "That code wasn't found. Check it with the friend who sent it.")
        case .failed: problemText
        }
    }

    private var problemText: Text {
        switch referrals.problem {
        case .unverified: Text(japanese ? "App Storeの記録を確認できませんでした。App Storeにサインインしているか確かめてください。" : "The App Store record couldn't be checked. Make sure you're signed in to the App Store.")
        case .noCodes: Text(japanese ? "コードを準備しています。少し時間をおいて、もう一度お試しください。" : "Codes are being prepared. Please try again a little later.")
        case .testEnvironment: Text(japanese ? "テスト用のビルドでは、贈るためのコードは受け取れません。" : "Codes to give aren't available in test builds.")
        case .offline, nil: Text(japanese ? "接続できませんでした。時間をおいて再試行してください。" : "Couldn't connect. Please try again later.")
        }
    }
}

/// Apple's own sheet for entering an offer code, used in TestFlight and App Review, where purchases are in
/// the sandbox and the program gives out no App Store codes.
struct OfferCodeSheet: ViewModifier {
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        if #available(iOS 27, *) {
            content.offerCodeRedemption(options: [], isPresented: $isPresented) { _ in }
        } else {
            content.offerCodeRedemption(isPresented: $isPresented)
        }
    }
}
