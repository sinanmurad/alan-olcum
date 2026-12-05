// IndexedDB: taramalar ve kareler cihazda saklanır; sayfa yenilense de kaybolmaz.
const DB_ADI = 'alan-olcum';
const SURUM = 1;

function ac() {
  return new Promise((coz, red) => {
    const istek = indexedDB.open(DB_ADI, SURUM);
    istek.onupgradeneeded = () => {
      const db = istek.result;
      if (!db.objectStoreNames.contains('taramalar')) db.createObjectStore('taramalar', { keyPath: 'id' });
      if (!db.objectStoreNames.contains('kareler')) {
        const s = db.createObjectStore('kareler', { keyPath: ['taramaId', 'sira'] });
        s.createIndex('tarama', 'taramaId');
      }
    };
    istek.onsuccess = () => coz(istek.result);
    istek.onerror = () => red(istek.error);
  });
}

async function islem(depo, mod, is) {
  const db = await ac();
  return new Promise((coz, red) => {
    const tx = db.transaction(depo, mod);
    const sonuc = is(tx.objectStore(depo));
    tx.oncomplete = () => coz(sonuc && 'result' in sonuc ? sonuc.result : sonuc);
    tx.onerror = () => red(tx.error);
  });
}

export const db = {
  taramaKaydet: (t) => islem('taramalar', 'readwrite', (s) => s.put(t)),
  tarama: (id) => islem('taramalar', 'readonly', (s) => s.get(id)),
  taramalar: () => islem('taramalar', 'readonly', (s) => s.getAll()),
  async taramaSil(id) {
    await islem('taramalar', 'readwrite', (s) => s.delete(id));
    await islem('kareler', 'readwrite', (s) => s.delete(IDBKeyRange.bound([id, 0], [id, Infinity])));
  },
  kareEkle: (taramaId, sira, blob, meta) => islem('kareler', 'readwrite', (s) => s.put({ taramaId, sira, blob, meta })),
  kareler: (taramaId) => islem('kareler', 'readonly', (s) => s.index('tarama').getAll(taramaId)),
};
