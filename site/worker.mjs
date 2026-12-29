export function prefersMarkdown(accept) {
  const types = new Map()
  for (const item of accept.toLowerCase().split(',')) {
    const [type,...params] = item.trim().split(/\s*;\s*/)
    const q = params.find(p => p.startsWith('q='))
    const value = q ? Number(q.slice(2)) : 1
    types.set(type, value >= 0 && value <= 1 ? value : 0)
  }
  const markdown = types.get('text/markdown') ?? 0
  const html = types.get('text/html') ?? types.get('text/*') ?? types.get('*/*') ?? 0
  return markdown > html
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url)
    if (url.hostname === 'www.blood-native.org' || (url.hostname === 'blood-native.org' && url.protocol === 'http:')) {
      url.protocol = 'https:'
      url.hostname = 'blood-native.org'
      return Response.redirect(url.href, 308)
    }
    const guide = url.pathname === '/'
    const markdown = guide && prefersMarkdown(request.headers.get('Accept') ?? '')
    if (markdown) url.pathname = '/index.md'
    const asset = await env.ASSETS.fetch(new Request(url, request))
    const response = new Response(asset.body, asset)
    if (guide) {
      response.headers.append('Vary','Accept')
      response.headers.set('Link','<https://blood-native.org/>; rel="canonical", </index.md>; rel="alternate"; type="text/markdown"')
    }
    if (asset.ok && url.pathname === '/index.md') {
      response.headers.set('Content-Type','text/markdown; charset=utf-8')
      response.headers.set('Link','<https://blood-native.org/>; rel="canonical"')
    }
    if (url.pathname.startsWith('/tour/') || url.pathname.startsWith('/counter/')) response.headers.set('X-Robots-Tag','noindex')
    return response
  }
}
