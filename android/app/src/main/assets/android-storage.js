/* Ephemeral DOM storage. native-storage.js mirrors only its approved keys to the vault. */
class PageStorage {
  #values = new Map();
  get length() { return this.#values.size; }
  key(i) { return [...this.#values.keys()][i] ?? null; }
  getItem(key) { return this.#values.get(String(key)) ?? null; }
  setItem(key, value) { this.#values.set(String(key), String(value)); }
  removeItem(key) { this.#values.delete(String(key)); }
  clear() { this.#values.clear(); }
}
for (const name of ['localStorage', 'sessionStorage']) {
  Object.defineProperty(window, name, {value: new PageStorage()});
}
const sendToLab = message => window.labAndroid.postMessage(JSON.stringify(message));
