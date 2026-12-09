// The WKWebView entry uses a file URL. Local fetches and GPU textures must not
// depend on cross-file CORS or a development HTTP server.
export function installPortraitRhythmAssets(entries, environment = globalThis) {
  const base = new URL('.', environment.document.baseURI);
  const resolveKey = input => {
    const url = new URL(typeof input === 'string' ? input : input.url, base);
    if (url.protocol !== base.protocol || url.host !== base.host || !url.pathname.startsWith(base.pathname)) return undefined;
    return decodeURIComponent(url.pathname.slice(base.pathname.length));
  };
  const resolve = input => {
    const entry = entries[resolveKey(input)];
    if (!entry) throw new Error('Unbundled rhythm asset: ' + input);
    if (entry.encoding !== 'base64') throw new Error('Expected a binary rhythm asset: ' + input);
    return `data:${entry.type};base64,${entry.data}`;
  };
  const assetFetch = async (input, options = {}) => {
    if ((options.method || input?.method || 'GET') !== 'GET') throw new Error('Rhythm assets are read-only.');
    const entry = entries[resolveKey(input)];
    if (!entry) throw new Error('Unbundled rhythm asset: ' + (input?.url || input));
    const body = entry.encoding === 'base64'
      ? Uint8Array.from(environment.atob(entry.data), character => character.charCodeAt(0))
      : entry.data;
    return new environment.Response(body, { status: 200, headers: { 'Content-Type': entry.type } });
  };
  environment.TuneTownAssets = Object.freeze({ resolve, fetch: assetFetch });
  environment.fetch = assetFetch;
}
