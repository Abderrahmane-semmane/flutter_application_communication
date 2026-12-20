function encodeInteger(integer) {
  const hex = integer.toString(16);
  const pairs = (hex.length % 2 ? '0' + hex : hex).match(/../g);
  const binary = String.fromCharCode(...pairs.map(pair => parseInt(pair, 16)));
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_');
}

async function prepareKey() {
  if (self.isSecureContext && self.crypto.subtle) {
    try {
      const { privateKey } = await self.crypto.subtle.generateKey({
        name: 'RSA-OAEP',
        modulusLength: 2048,
        publicExponent: new Uint8Array([1, 0, 1]),
        hash: 'SHA-256',
      }, true, ['encrypt', 'decrypt']);
      const { n, e, d, p, q } = await self.crypto.subtle.exportKey('jwk', privateKey);
      return { n, e, d, p, q };
    } catch (_) {
      // Use the local generator if Web Crypto cannot generate the key.
    }
  }

  // node-forge's browser bundle expects the window global.
  self.window = self;
  importScripts('vendor/forge/forge.min.js');
  const { privateKey } = self.forge.pki.rsa.generateKeyPair({
    bits: 2048,
    e: 65537,
    prng: {
      getBytesSync(length) {
        const bytes = self.crypto.getRandomValues(new Uint8Array(length));
        return String.fromCharCode(...bytes);
      },
    },
  });
  const { n, e, d, p, q } = privateKey;
  return Object.fromEntries(Object.entries({ n, e, d, p, q })
    .map(([name, integer]) => [name, encodeInteger(integer)]));
}

prepareKey().then(
  key => self.postMessage(JSON.stringify(key)),
  () => self.postMessage('null'),
);
