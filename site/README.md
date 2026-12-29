# Blood Native guide

From the checkout run these commands.

```sh
cd site
npm ci
npm run build
npm test
npm start
```

Open http://127.0.0.1:49411/. The static output is in site/dist. The guide reads docs/GUIDE.md and copies native screenshots from site/screens. Capture replacements using the iOS Simulator or Android emulator, retaining the platform and example names.

For a smoke test, switch between all three screens on both platforms. Confirm the image and caption change. Search for Motion and repeat on a narrow screen.

The visual reference is the [Blood language site](https://blood-lang.org/). Anton ships with Tour. JetBrains Mono comes from Fontsource. Both font licenses are included in the build.

## Publish

Install the Cloudflare CLI with `npm install -g wrangler@4` and sign in with `wrangler login`. After building and testing, run `wrangler deploy` from this directory with the Cloudflare account that owns blood-native.org. The Worker serves the static files, redirects www to the main host and offers Markdown at /index.md or via an explicit Accept preference on /. Check the canonical link, /robots.txt, /sitemap.xml and /llms.txt after deployment. Select Android and Counter and resize across 890px. The same screenshot should remain selected.
