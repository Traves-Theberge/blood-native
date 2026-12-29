# Blood Native guide

Use the compiler and WebAssembly tools in [Contributing](../CONTRIBUTING.md). From the checkout run these commands.

```sh
npm ci
cd site
npm ci
npm run build
npm test
npm start
```

Open http://127.0.0.1:49411/. The static output is in site/dist. Serve it over HTTP with application/wasm support.

The build reads docs/GUIDE.md and compiles examples/tour and examples/counter with Blood Native's web export. The phone switch changes the viewport, bezel and screen dimensions. Both run the browser host. Use the [Plasma tests](../standalone/README.md#verify) for native behavior. The web build cannot demonstrate camera, haptics or every native module.

For a smoke test, open Tour, pick Springs and press Jump. Change the phone frame, restart the preview, then select Counter and press More. Search for Motion with the slash key and copy an example. Repeat on a narrow screen.

The visual reference is the [Blood language site](https://blood-lang.org/). Anton ships with Tour. JetBrains Mono comes from Fontsource. Both font licenses are included in the build.

## Publish

Install the Cloudflare CLI with `npm install -g wrangler@4` and sign in with `wrangler login`. After building and testing, run `wrangler deploy` from this directory with the Cloudflare account that owns blood-native.org. The Worker serves the static files, redirects www to the main host and offers Markdown at /index.md or via an explicit Accept preference on /. Check the canonical link, /robots.txt, /sitemap.xml and /llms.txt after deployment. Switch to Counter, change its value and resize across 890px. The count should stay the same.
