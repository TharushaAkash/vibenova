# VibeNova AI Proxy (Cloudflare Worker)

Securely proxies Gemini AI Lyrics and Multimodal Audio Song Search without exposing your `GEMINI_API_KEY` in the app or GitHub repository.

## Option A — Deploy via Cloudflare Dashboard (2 minutes, no CLI needed)
1. Go to [dash.cloudflare.com](https://dash.cloudflare.com/) → **Workers & Pages** → **Create** → **Create Worker**.
2. Name it `vibenova-ai-proxy` and click **Deploy**.
3. Click **Edit Code**, replace everything with the contents of `worker.js`, and click **Deploy**.
4. Go to **Settings** → **Variables and Secrets** → **+ Add** → select **Secret**:
   - **Variable name**: `GEMINI_API_KEY`
   - **Value**: *(paste your Gemini API key)*
   - Click **Deploy**.
5. Open `https://vibenova-ai-proxy.<your-subdomain>.workers.dev/health` in your browser — you should see `{"ok":true,"service":"vibenova-ai-proxy","keyConfigured":true}`.

## Option B — Deploy via CLI (`wrangler`)
```powershell
cd cloudflare-worker
npx wrangler login
npx wrangler secret put GEMINI_API_KEY
npx wrangler deploy
```
