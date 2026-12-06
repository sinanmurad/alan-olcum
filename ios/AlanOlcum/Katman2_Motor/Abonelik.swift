import StoreKit
import SwiftUI

/// Satış altyapısı (StoreKit 2). ŞU AN KAPALI: `etkin = false` iken her özellik ücretsiz açıktır.
/// Açmak için gerekenler (App Store Connect):
///   1. Business > banka hesabı ve vergi formları (Paid Apps sözleşmesi aktif olmalı).
///   2. Uygulama > Monetization > Subscriptions: "Alan Ölçüm Pro" grubu ve aşağıdaki iki ürün.
///   3. `etkin = true` yapıp yeni build.
enum Abonelik {
    static let etkin = false
    static let urunler = ["com.sinanmurad.alanolcum.pro.aylik", "com.sinanmurad.alanolcum.pro.yillik"]
}

@MainActor
final class ProDurumu: ObservableObject {
    static let paylasilan = ProDurumu()

    @Published private(set) var pro = !Abonelik.etkin
    @Published private(set) var urunler: [Product] = []
    @Published private(set) var hata: String?
    private var dinleyici: Task<Void, Never>?

    init() {
        guard Abonelik.etkin else { return }
        dinleyici = Task { [weak self] in
            for await sonuc in Transaction.updates {
                if case .verified(let t) = sonuc { await t.finish() }
                await self?.yenile()
            }
        }
        Task { await yenile(); await urunleriYukle() }
    }

    func urunleriYukle() async {
        guard Abonelik.etkin else { return }
        do { urunler = try await Product.products(for: Abonelik.urunler).sorted { $0.price < $1.price } } catch { hata = error.localizedDescription }
    }

    func yenile() async {
        guard Abonelik.etkin else { pro = true; return }
        var aktif = false
        for await sonuc in Transaction.currentEntitlements {
            if case .verified(let t) = sonuc, Abonelik.urunler.contains(t.productID), t.revocationDate == nil { aktif = true }
        }
        pro = aktif
    }

    func satinAl(_ u: Product) async {
        do {
            if case .success(let s) = try await u.purchase(), case .verified(let t) = s {
                await t.finish()
                await yenile()
            }
        } catch { hata = error.localizedDescription }
    }

    func geriYukle() async {
        try? await AppStore.sync()
        await yenile()
    }
}

/// Abonelik sayfası (etkin olunca kilitli özelliklerden açılır).
struct AbonelikSayfasi: View {
    @ObservedObject var durum = ProDurumu.paylasilan
    @Environment(\.dismiss) private var kapat

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("Kotlu plan, PDF ve DXF", systemImage: "doc.richtext")
                    Label("Hafriyat ve konsepten metraj", systemImage: "list.bullet.rectangle")
                    Label("Konsepti sahada AR ile gösterme", systemImage: "arkit")
                } header: { Text("Alan Ölçüm Pro") }
                Section {
                    ForEach(durum.urunler, id: \.id) { u in
                        Button { Task { await durum.satinAl(u) } } label: {
                            HStack { Text(u.displayName); Spacer(); Text(u.displayPrice).bold() }
                        }
                    }
                    Button("Satın alımları geri yükle") { Task { await durum.geriYukle() } }
                }
                if let h = durum.hata { Text(h).foregroundStyle(.red).font(.footnote) }
            }
            .navigationTitle("Pro")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { kapat() } } }
            .task { await durum.urunleriYukle() }
        }
    }
}
