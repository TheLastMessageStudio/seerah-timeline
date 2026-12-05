import 'dotenv/config';
import express from 'express';
import helmet from 'helmet';
import pg from 'pg';
import jwt from 'jsonwebtoken';
import crypto from 'node:crypto';
import fs from 'node:fs';

const { Pool } = pg;
const app = express();
app.set('trust proxy', 1);
const pool = new Pool({ connectionString: process.env.DATABASE_URL, ssl: process.env.NODE_ENV === 'production' ? { rejectUnauthorized: false } : undefined });
const PORT = Number(process.env.PORT || 8080);
const API = 'https://www.patreon.com/api/oauth2/v2';
const allowedTiers = JSON.parse(process.env.PATREON_ALLOWED_TIERS || '{}');
// Le créateur ne peut pas être membre de sa propre campagne : il reçoit donc tous les droits
// configurés. PATREON_ADMIN_USER_IDS (IDs Patreon séparés par des virgules) permet d'ajouter des testeurs.
const adminUserIds = new Set((process.env.PATREON_ADMIN_USER_IDS || '').split(',').map(x => x.trim()).filter(Boolean));
// Tous les droits connus de l'app, même si PATREON_ALLOWED_TIERS est vide ou incomplet.
const APP_ENTITLEMENTS = ['events', 'biographies', 'map', 'family_tree', 'library'];
const allEntitlements = [...new Set([...APP_ENTITLEMENTS, ...Object.values(allowedTiers).flatMap(t => t.entitlements || [])])];
if (!Object.keys(allowedTiers).length) console.warn('PATREON_ALLOWED_TIERS est vide : aucun membre payant ne recevra de droits Premium.');
// crossOriginResourcePolicy : les réponses JSON doivent pouvoir être lues par le site web de Majlis.
app.use(helmet({ crossOriginResourcePolicy: { policy: 'cross-origin' } }));

// ---------------------------------------------------------------------------
// Majlis (jeux en famille) utilise ce même serveur, les mêmes identifiants Patreon
// et la même base. Le site web doit pouvoir appeler l'API (CORS).
// ---------------------------------------------------------------------------
const MAJLIS_URL = process.env.MAJLIS_URL || 'https://thelastmessageoff.github.io/majlis/#premium';
const corsOrigins = new Set((process.env.CORS_ORIGINS || 'https://thelastmessageoff.github.io,https://thelastmessagestudio.github.io,https://thelastmessage-website.github.io,http://localhost:5173,http://localhost:4173,https://localhost,capacitor://localhost')
  .split(',').map(x => x.trim()).filter(Boolean));
app.use((req, res, next) => {
  const origin = req.headers.origin;
  if (origin && corsOrigins.has(origin)) {
    res.set('Access-Control-Allow-Origin', origin);
    res.set('Vary', 'Origin');
    res.set('Access-Control-Allow-Headers', 'Authorization, Content-Type');
    res.set('Access-Control-Allow-Methods', 'GET, POST, PUT, OPTIONS');
    res.set('Access-Control-Max-Age', '86400');
  }
  if (req.method === 'OPTIONS') return res.sendStatus(204);
  next();
});
// L'état OAuth commence par « mj_ » quand la connexion vient de Majlis : aucune colonne en plus.
const MAJLIS_STATE_PREFIX = 'mj_';
// « sw_ » : connexion lancée depuis la version navigateur de Seerah Timeline.
const SEERAH_WEB_STATE_PREFIX = 'sw_';
const SEERAH_WEB_URL = process.env.SEERAH_WEB_URL || 'https://thelastmessageoff.github.io/seerah/';
// Niveaux qui débloquent Majlis Premium (nom exact + montant exact, jamais le prix seul).
// Traveller (2 $) débloque Majlis, mais toujours pas le Premium de Seerah Timeline.
const MAJLIS_TIERS = JSON.parse(process.env.MAJLIS_ALLOWED_TIERS || '{"Traveller":200,"Explorer":500,"Companion":1000}');
// ---------------------------------------------------------------------------
// Site « The Last Message » (tous les projets + bibliothèque de fichiers).
// « hb_ » : connexion lancée depuis ce site. Niveau 1 = Traveller, 2 = Explorer, 3 = Companion.
// ---------------------------------------------------------------------------
const HUB_STATE_PREFIX = 'hb_';
const HUB_URL = process.env.HUB_URL || 'https://thelastmessageoff.github.io/library/';
const HUB_TIERS = JSON.parse(process.env.HUB_TIERS || '{"Traveller":[200,1],"Explorer":[500,2],"Companion":[1000,3]}');
function appFor(state) {
  const s = String(state || '');
  if (s.startsWith(MAJLIS_STATE_PREFIX)) return { name: 'Majlis', url: (code) => MAJLIS_URL, deep: false };
  // Version web : retour automatique vers la page de l'appli, qui récupère la session par polling.
  if (s.startsWith(HUB_STATE_PREFIX)) return { name: 'The Last Message', url: (code) => HUB_URL, deep: true };
  if (s.startsWith(SEERAH_WEB_STATE_PREFIX)) return { name: 'Seerah Timeline', url: (code) => SEERAH_WEB_URL, deep: true };
  return { name: 'Seerah Timeline', url: (code) => `seerahtimeline://patreon/callback?${code}`, deep: true };
}
app.use('/v1', (req, res, next) => {
  // Basic per-process throttling; put a shared proxy/WAF rate limit in front in production.
  const now = Date.now();
  app.locals.rateBuckets ||= new Map();
  const key = req.ip; const bucket = app.locals.rateBuckets.get(key) || { start: now, count: 0 };
  if (now - bucket.start > 60_000) { bucket.start = now; bucket.count = 0; }
  bucket.count += 1; app.locals.rateBuckets.set(key, bucket);
  if (bucket.count > 60) return res.status(429).json({ error: 'rate_limited' });
  next();
});
app.use('/v1/patreon/webhook', express.raw({ type: '*/*', limit: '1mb' }));
app.use(express.json({ limit: '32kb' }));

function required(name) { const value = process.env[name]; if (!value) throw new Error(`Missing env ${name}`); return value; }
function hash(value) { return crypto.createHash('sha256').update(value).digest('hex'); }
function encrypt(value) {
  const key = Buffer.from(required('TOKEN_ENCRYPTION_KEY'), 'hex');
  if (key.length !== 32) throw new Error('TOKEN_ENCRYPTION_KEY must be 32 bytes hex');
  const iv = crypto.randomBytes(12); const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
  const body = Buffer.concat([cipher.update(value, 'utf8'), cipher.final()]);
  return [iv, cipher.getAuthTag(), body].map(x => x.toString('base64url')).join('.');
}
function decrypt(value) {
  const [iv, tag, body] = value.split('.').map(x => Buffer.from(x, 'base64url'));
  const decipher = crypto.createDecipheriv('aes-256-gcm', Buffer.from(required('TOKEN_ENCRYPTION_KEY'), 'hex'), iv);
  decipher.setAuthTag(tag); return Buffer.concat([decipher.update(body), decipher.final()]).toString('utf8');
}
function issueSession(installationId) { return jwt.sign({ sub: installationId, aud: 'seerah-app' }, required('APP_JWT_SECRET'), { expiresIn: '90d', issuer: 'seerah-patreon-api' }); }
function auth(req, res, next) {
  try { const token = (req.headers.authorization || '').replace(/^Bearer\s+/i, ''); const p = jwt.verify(token, required('APP_JWT_SECRET'), { audience: 'seerah-app', issuer: 'seerah-patreon-api' }); req.installationId = p.sub; next(); }
  catch { res.status(401).json({ error: 'invalid_session' }); }
}
async function tokenRequest(form) {
  const response = await fetch('https://www.patreon.com/api/oauth2/token', { method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded', 'User-Agent': 'Seerah Timeline Patreon Integration' }, body: new URLSearchParams(form) });
  const data = await response.json(); if (!response.ok) throw new Error(`Patreon token exchange failed: ${response.status}`); return data;
}
async function apiGet(path, accessToken) {
  const response = await fetch(`${API}${path}`, { headers: { Authorization: `Bearer ${accessToken}`, Accept: 'application/json', 'User-Agent': 'Seerah Timeline Patreon Integration' } });
  const data = await response.json(); if (!response.ok) throw new Error(`Patreon API error ${response.status}`); return data;
}
async function freshTokens(link) {
  if (!link.token_expires_at || new Date(link.token_expires_at).getTime() > Date.now() + 60_000) return { access: decrypt(link.access_token_enc), refresh: link.refresh_token_enc ? decrypt(link.refresh_token_enc) : null, expiresAt: link.token_expires_at };
  if (!link.refresh_token_enc) throw new Error('Patreon refresh token missing');
  const refreshed = await tokenRequest({ grant_type: 'refresh_token', refresh_token: decrypt(link.refresh_token_enc), client_id: required('PATREON_CLIENT_ID'), client_secret: required('PATREON_CLIENT_SECRET') });
  const expiresAt = new Date(Date.now() + Number(refreshed.expires_in || 0) * 1000);
  await pool.query('UPDATE patreon_links SET access_token_enc=$1, refresh_token_enc=$2, token_expires_at=$3, updated_at=NOW() WHERE installation_id=$4', [encrypt(refreshed.access_token), refreshed.refresh_token ? encrypt(refreshed.refresh_token) : link.refresh_token_enc, expiresAt, link.installation_id]);
  return { access: refreshed.access_token, refresh: refreshed.refresh_token, expiresAt };
}
async function loadMembership(accessToken) {
  // Patreon API v2 requires nested includes and explicit fields for related resources.
  const query = new URLSearchParams({
    include: 'memberships.campaign,memberships.currently_entitled_tiers,campaign',
    'fields[user]': 'full_name,image_url,thumb_url',
    'fields[member]': 'patron_status,last_charge_status,last_charge_date,currently_entitled_amount_cents',
    'fields[tier]': 'title,amount_cents',
  });
  const identity = await apiGet(`/identity?${query.toString()}`, accessToken);
  const user = identity.data;
  const included = identity.included || [];
  const members = included.filter(x => x.type === 'member');
  const selected = members.find(m => String(m.relationships?.campaign?.data?.id) === String(required('PATREON_CAMPAIGN_ID'))) || null;
  const entitled = selected?.relationships?.currently_entitled_tiers?.data || [];
  const tiersById = new Map(included.filter(x => x.type === 'tier').map(x => [String(x.id), x]));
  const eligible = entitled.map(ref => {
    const tierData = tiersById.get(String(ref.id));
    const title = tierData?.attributes?.title || '';
    const amount = Number(tierData?.attributes?.amount_cents);
    const rule = allowedTiers[title];
    // Match both the exact configured tier name and its configured amount. Never infer access from price alone.
    return rule && amount === Number(rule.amount_cents) ? { id: String(ref.id), title, rule } : null;
  }).filter(Boolean).sort((a, b) => Number(b.rule.rank || 0) - Number(a.rule.rank || 0));
  const chosen = eligible[0] || null;
  const campaignId = required('PATREON_CAMPAIGN_ID');
  const ownedCampaignId = user?.relationships?.campaign?.data?.id ? String(user.relationships.campaign.data.id) : null;
  const isCreator = ownedCampaignId === String(campaignId);
  const isAdmin = isCreator || adminUserIds.has(String(user?.id));
  if (ownedCampaignId && !isCreator) {
    // Aide au diagnostic : si c'est ton propre compte, cette valeur est ton PATREON_CAMPAIGN_ID.
    console.warn(`Patreon user ${user?.id} owns campaign ${ownedCampaignId}, configured PATREON_CAMPAIGN_ID is ${campaignId}`);
  }
  // Accès Majlis : membre actif d'un des niveaux MAJLIS_TIERS (calculé à chaque vérification, rien en base).
  const majlisTier = (selected?.attributes?.patron_status === 'active_patron')
    ? entitled.map(ref => tiersById.get(String(ref.id))).find(td => td && Number(MAJLIS_TIERS[td.attributes?.title]) === Number(td.attributes?.amount_cents))
    : null;
  // Niveau du site : le plus haut niveau actif (nom exact + montant exact).
  const hubLevel = (selected?.attributes?.patron_status === 'active_patron')
    ? Math.max(0, ...entitled.map(ref => tiersById.get(String(ref.id))).map(td => {
        const rule = td && HUB_TIERS[td.attributes?.title];
        return rule && Number(rule[0]) === Number(td.attributes?.amount_cents) ? Number(rule[1]) : 0;
      }))
    : 0;
  if (isAdmin) {
    return {
      hubLevel: 3,
      majlis: true, majlisTierName: isCreator ? 'Créateur (accès complet)' : 'Testeur (accès complet)',
      userId: user?.id, patreonName: user?.attributes?.full_name || null, patreonImage: user?.attributes?.thumb_url || user?.attributes?.image_url || null, memberId: selected?.id || null,
      tierId: null, tierCode: isCreator ? 'creator' : 'admin',
      tierName: isCreator ? 'Créateur (accès complet)' : 'Testeur (accès complet)',
      entitlements: allEntitlements, premium: true,
      patronStatus: selected?.attributes?.patron_status || null,
      lastChargeStatus: selected?.attributes?.last_charge_status || null, validUntil: null,
    };
  }
  const memberStatus = selected?.attributes?.patron_status || null;
  const chargeStatus = selected?.attributes?.last_charge_status || null;
  const active = memberStatus === 'active_patron' && Boolean(chosen);
  const entitlements = active ? (chosen.rule.entitlements || []) : [];
  return {
    hubLevel,
    majlis: Boolean(majlisTier), majlisTierName: majlisTier?.attributes?.title || null,
    userId: user?.id, patreonName: user?.attributes?.full_name || null, patreonImage: user?.attributes?.thumb_url || user?.attributes?.image_url || null, memberId: selected?.id || null,
    tierId: chosen?.id || null, tierCode: chosen?.rule.code || null,
    tierName: chosen?.rule.label || chosen?.title || null,
    entitlements: [...new Set(entitlements)], premium: active,
    patronStatus: memberStatus, lastChargeStatus: chargeStatus, validUntil: null,
  };
}
async function syncLink(installationId) {
  const result = await pool.query('SELECT * FROM patreon_links WHERE installation_id=$1 AND is_connected=TRUE', [installationId]);
  if (!result.rowCount) return null;
  const link = result.rows[0]; const tokens = await freshTokens(link); const membership = await loadMembership(tokens.access);
  await pool.query(`UPDATE patreon_links SET patreon_member_id=$1,is_premium=$2,tier_id=$3,tier_code=$4,tier_name=$5,entitlements=$6,patron_status=$7,last_charge_status=$8,valid_until=$9,last_verified_at=NOW(),updated_at=NOW() WHERE installation_id=$10`, [membership.memberId, membership.premium, membership.tierId, membership.tierCode, membership.tierName, JSON.stringify(membership.entitlements), membership.patronStatus, membership.lastChargeStatus, membership.validUntil, installationId]);
  return membership;
}

// Politique de confidentialité (lien depuis l'application).
const PRIVACY_HTML = `<!doctype html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Seerah Timeline — Politique de confidentialité</title>
<style>body{margin:0;background:#F4EBD8;color:#1d2a24;font:16px/1.6 system-ui,-apple-system,sans-serif}main{max-width:720px;margin:0 auto;padding:28px 20px 60px}
h1{font-family:Georgia,serif;color:#124B36}h2{font-family:Georgia,serif;color:#124B36;margin-top:32px}section{background:#FBF7ED;border:1px solid #d9c9a3;border-radius:16px;padding:6px 20px 14px;margin-top:18px}
[dir=rtl]{text-align:right}small{color:#6b6252}</style></head><body><main>
<h1>Politique de confidentialité</h1><small>Seerah Timeline · version 1.0 · mise à jour le 19 novembre 2026</small>
<section><h2>Ce qui reste sur ton téléphone</h2><p>Tes favoris, ta progression de lecture, ton historique, ta langue et ton thème sont enregistrés uniquement sur ton appareil. Ils ne sont jamais envoyés à un serveur.</p></section>
<section><h2>Ce qui passe par notre serveur (uniquement si tu connectes Patreon)</h2><ul>
<li>un identifiant aléatoire propre à cette installation de l'application ;</li>
<li>ton identifiant Patreon et le nom de ton compte Patreon, pour afficher le compte connecté ;</li>
<li>ton statut de membre et ton niveau de soutien, pour débloquer le contenu Premium ;</li>
<li>les jetons d'accès fournis par Patreon, chiffrés sur le serveur, pour revérifier ton abonnement.</li></ul>
<p>Nous ne recevons ni ton adresse e-mail, ni ton mot de passe, ni tes informations de paiement : le paiement est entièrement géré par Patreon.</p></section>
<section><h2>Ce que nous ne faisons pas</h2><p>Aucune publicité, aucun outil de pistage ou de mesure d'audience, aucune revente ni partage de données avec des tiers.</p></section>
<section><h2>Durée et suppression</h2><p>Le bouton « Se déconnecter de Patreon » dans l'application supprime les jetons d'accès et retire l'accès Premium. Tu peux aussi retirer l'autorisation depuis les paramètres de ton compte Patreon. Pour une suppression complète de tes données, écris-nous à l'adresse ci-dessous.</p></section>
<section><h2>Prestataires techniques</h2><p>Le serveur est hébergé par Render et la base de données par Supabase. Patreon traite les paiements selon sa propre politique de confidentialité.</p></section>
<section><h2>Contact</h2><p>Pour toute question : via la page Patreon de Seerah Timeline${process.env.CONTACT_EMAIL ? ` ou par e-mail à ${process.env.CONTACT_EMAIL}` : ''}.</p></section>
<section lang="en"><h2>English summary</h2><p>Favourites, progress and settings stay on your device. If you connect Patreon, our server stores a random install ID, your Patreon user ID and display name, your membership tier, and encrypted Patreon access tokens, only to unlock Premium. No email, password or payment data, no ads, no tracking, no data selling. Disconnecting Patreon in the app deletes the tokens.</p></section>
<section lang="ar" dir="rtl"><h2>ملخص بالعربية</h2><p>تبقى المفضلة والتقدم والإعدادات على جهازك. إذا ربطت حساب Patreon، يحفظ خادمنا معرّفًا عشوائيًا للتثبيت، ومعرّف حسابك واسمه على Patreon، ومستوى اشتراكك، ورموز الوصول مشفّرة، وذلك فقط لفتح المحتوى المميز. لا بريد إلكتروني ولا كلمة مرور ولا بيانات دفع، ولا إعلانات ولا تتبع ولا بيع للبيانات. فصل الحساب من التطبيق يحذف رموز الوصول.</p></section>
</main></body></html>`;
app.get('/privacy', (_req, res) => res.set('Cache-Control', 'public, max-age=3600').type('html').send(PRIVACY_HTML));

app.get('/health', (_req, res) => res.json({ ok: true, service: 'seerah-patreon-api' }));
app.get('/v1/patreon/tiers', (_req, res) => res.json({ tiers: Object.entries(allowedTiers).map(([name, t]) => ({ name, amount_cents: t.amount_cents, code: t.code, label: t.label, premium: true })) }));
app.post('/v1/patreon/oauth/start', async (req, res) => {
  try {
    const { installation_id: installationId, poll_secret: pollSecret, app: clientApp } = req.body || {};
    if (!/^[0-9a-f-]{36}$/i.test(installationId || '')) return res.status(400).json({ error: 'invalid_installation_id' });
    if (pollSecret !== undefined && (typeof pollSecret !== 'string' || pollSecret.length < 32 || pollSecret.length > 128)) {
      return res.status(400).json({ error: 'invalid_poll_secret' });
    }
    // Nettoyage opportuniste des anciennes tentatives.
    await pool.query("DELETE FROM oauth_states WHERE expires_at < NOW() - INTERVAL '1 day'");
    const state = (clientApp === 'majlis' ? MAJLIS_STATE_PREFIX : clientApp === 'seerah_web' ? SEERAH_WEB_STATE_PREFIX : clientApp === 'hub' ? HUB_STATE_PREFIX : '') + crypto.randomBytes(32).toString('base64url');
    await pool.query('INSERT INTO oauth_states(state_hash,installation_id,poll_hash,expires_at) VALUES($1,$2,$3,NOW()+INTERVAL \'20 minutes\')', [hash(state), installationId, pollSecret ? hash(pollSecret) : null]);
    const url = new URL('https://www.patreon.com/oauth2/authorize');
    url.search = new URLSearchParams({ response_type: 'code', client_id: required('PATREON_CLIENT_ID'), redirect_uri: required('PATREON_REDIRECT_URI'), scope: 'identity identity.memberships campaigns', state }).toString();
    res.json({ authorization_url: url.toString() });
  } catch (e) { console.error('OAuth start failed', e); res.status(500).json({ error: 'oauth_start_failed' }); }
});
// Page affichée dans le navigateur à la fin de l'autorisation.
// On n'utilise plus une redirection 302 directe vers seerahtimeline:// : les navigateurs
// (Chrome Android notamment) la bloquent souvent sans rien afficher, l'utilisateur reste
// sur la page Patreon, reclique sur « Autoriser » et tombe sur « Session expirée ».
function resultPage(res, status, { title, message, appUrl = null, appName = 'Seerah Timeline', autoOpen = true }) {
  const button = appUrl
    ? `<a class="btn" href="${appUrl}">Retourner dans ${appName}</a>`
    : '';
  // Le retour automatique vers l'appli mobile (seerahtimeline://) ; pour Majlis (site web) on laisse cliquer.
  const refresh = appUrl && autoOpen ? `<meta http-equiv="refresh" content="0;url=${appUrl}">` : '';
  res.status(status).set('Cache-Control', 'no-store').type('html').send(`<!doctype html>
<html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">${refresh}
<title>${title}</title>
<style>
body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:#F4EBD8;font-family:system-ui,-apple-system,sans-serif;color:#1d2a24}
.card{max-width:420px;margin:24px;padding:32px 28px;background:#FBF7ED;border:1px solid #d9c9a3;border-radius:20px;text-align:center;box-shadow:0 10px 30px rgba(18,75,54,.12)}
h1{font-family:Georgia,serif;color:#124B36;font-size:22px;margin:0 0 12px}
p{line-height:1.55;margin:0 0 22px}
.btn{display:inline-block;background:#124B36;color:#fff;text-decoration:none;font-weight:700;padding:14px 22px;border-radius:14px}
small{display:block;margin-top:18px;color:#6b6252}
</style></head><body><div class="card"><h1>${title}</h1><p>${message}</p>${button}
<small>Tu peux aussi simplement revenir dans l’application : la connexion y sera détectée automatiquement.</small></div></body></html>`);
}

app.get('/v1/patreon/oauth/callback', async (req, res) => {
  let stateHash = null;
  try {
    const { code, state, error: oauthError } = req.query;
    if (oauthError) return resultPage(res, 400, { title: 'Autorisation refusée', message: 'Tu as refusé l’accès sur Patreon. Reviens dans l’application pour réessayer.' });
    if (!code || !state) return resultPage(res, 400, { title: 'Lien invalide', message: 'Cette page de connexion est incomplète. Relance la connexion depuis l’application.' });
    stateHash = hash(String(state));
    const target = appFor(state);
    const brand = (extra) => ({ appName: target.name, autoOpen: target.deep, ...extra });
    // On marque l'état comme utilisé au lieu de le supprimer : un deuxième clic sur
    // « Autoriser » doit afficher un message clair, pas « Session expirée ».
    const stateResult = await pool.query('UPDATE oauth_states SET consumed_at=NOW() WHERE state_hash=$1 AND expires_at>NOW() AND consumed_at IS NULL RETURNING installation_id', [stateHash]);
    if (!stateResult.rowCount) {
      const existing = await pool.query('SELECT completed_at, failed_at FROM oauth_states WHERE state_hash=$1', [stateHash]);
      const row = existing.rows[0];
      if (row?.completed_at) return resultPage(res, 200, brand({ title: 'Compte Patreon connecté', message: `La connexion a déjà été validée. Retourne dans ${target.name}.`, appUrl: target.url('status=done') }));
      if (row && !row.failed_at) return resultPage(res, 200, brand({ title: 'Connexion en cours…', message: 'Ta première autorisation est en cours de traitement. Retourne dans l’application, ton accès va s’afficher.', appUrl: target.url('status=pending') }));
      return resultPage(res, 400, brand({ title: 'Session expirée', message: `Cette tentative de connexion n’est plus valable. Retourne dans ${target.name} et relance la connexion.` }));
    }
    const installationId = stateResult.rows[0].installation_id;
    const tokens = await tokenRequest({ grant_type: 'authorization_code', code: String(code), client_id: required('PATREON_CLIENT_ID'), client_secret: required('PATREON_CLIENT_SECRET'), redirect_uri: required('PATREON_REDIRECT_URI') });
    const membership = await loadMembership(tokens.access_token);
    if (!membership.userId) throw new Error('Patreon returned no user profile');
    const expiresAt = new Date(Date.now() + Number(tokens.expires_in || 0) * 1000);
    await pool.query(`INSERT INTO patreon_links(installation_id,patreon_user_id,patreon_member_id,access_token_enc,refresh_token_enc,token_expires_at,is_connected,is_premium,tier_id,tier_code,tier_name,entitlements,patron_status,last_charge_status,last_verified_at)
      VALUES($1,$2,$3,$4,$5,$6,TRUE,$7,$8,$9,$10,$11,$12,$13,NOW())
      ON CONFLICT(installation_id) DO UPDATE SET patreon_user_id=EXCLUDED.patreon_user_id,patreon_member_id=EXCLUDED.patreon_member_id,access_token_enc=EXCLUDED.access_token_enc,refresh_token_enc=EXCLUDED.refresh_token_enc,token_expires_at=EXCLUDED.token_expires_at,is_connected=TRUE,is_premium=EXCLUDED.is_premium,tier_id=EXCLUDED.tier_id,tier_code=EXCLUDED.tier_code,tier_name=EXCLUDED.tier_name,entitlements=EXCLUDED.entitlements,patron_status=EXCLUDED.patron_status,last_charge_status=EXCLUDED.last_charge_status,last_verified_at=NOW(),updated_at=NOW()`, [installationId, membership.userId, membership.memberId, encrypt(tokens.access_token), tokens.refresh_token ? encrypt(tokens.refresh_token) : null, expiresAt, membership.premium, membership.tierId, membership.tierCode, membership.tierName, JSON.stringify(membership.entitlements), membership.patronStatus, membership.lastChargeStatus]);
    const oneTime = crypto.randomBytes(32).toString('base64url');
    await pool.query('INSERT INTO app_sessions(code_hash,installation_id,expires_at) VALUES($1,$2,NOW()+INTERVAL \'10 minutes\')', [hash(oneTime), installationId]);
    await pool.query('UPDATE oauth_states SET completed_at=NOW() WHERE state_hash=$1', [stateHash]);
    return resultPage(res, 200, brand({
      title: 'Compte Patreon connecté ✓',
      message: membership.premium ? `Ton soutien a bien été vérifié. Retourne dans ${target.name} pour profiter de ton accès.` : 'Ton compte est relié. Aucun niveau Premium n’a été détecté pour l’instant ; tu pourras vérifier ton abonnement dans l’application.',
      appUrl: target.url(`code=${encodeURIComponent(oneTime)}`),
    }));
  } catch (e) {
    console.error('OAuth callback failed', e);
    if (stateHash) await pool.query('UPDATE oauth_states SET failed_at=NOW() WHERE state_hash=$1', [stateHash]).catch(() => {});
    return resultPage(res, 500, { ...(req.query?.state ? { appName: appFor(req.query.state).name, autoOpen: appFor(req.query.state).deep } : {}), title: 'La connexion a échoué', message: 'Patreon n’a pas pu confirmer ton compte. Retourne dans l’application et réessaie.' });
  }
});

// Solution de secours sans deep link : l'app interroge le serveur avec un secret
// qu'elle seule connaît (envoyé haché au démarrage du flux).
app.post('/v1/patreon/oauth/poll', async (req, res) => {
  try {
    const { installation_id: installationId, poll_secret: pollSecret } = req.body || {};
    if (typeof installationId !== 'string' || !/^[0-9a-f-]{36}$/i.test(installationId) ||
        typeof pollSecret !== 'string' || pollSecret.length < 32 || pollSecret.length > 128) {
      return res.status(400).json({ error: 'invalid_poll_request' });
    }
    const result = await pool.query('SELECT state_hash, completed_at, failed_at, delivered_at, expires_at FROM oauth_states WHERE poll_hash=$1 AND installation_id=$2', [hash(pollSecret), installationId]);
    const row = result.rows[0];
    if (!row) return res.status(404).json({ status: 'unknown' });
    if (row.failed_at) return res.json({ status: 'failed' });
    if (!row.completed_at) {
      // 30 min de marge : la connexion à Patreon (mot de passe, 2FA…) peut être longue.
      return res.json({ status: new Date(row.expires_at).getTime() + 10 * 60_000 < Date.now() ? 'expired' : 'pending' });
    }
    const delivered = await pool.query('UPDATE oauth_states SET delivered_at=NOW() WHERE state_hash=$1 AND delivered_at IS NULL RETURNING state_hash', [row.state_hash]);
    if (!delivered.rowCount) return res.json({ status: 'already_delivered' });
    return res.json({ status: 'done', session_token: issueSession(installationId) });
  } catch (e) {
    console.error('OAuth poll failed', e);
    return res.status(500).json({ error: 'oauth_poll_failed' });
  }
});
app.post('/v1/patreon/oauth/exchange', async (req, res) => {
  try {
    const { code, installation_id: installationId } = req.body || {};
    if (typeof code !== 'string' || code.length < 20 ||
        typeof installationId !== 'string' ||
        !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(installationId)) {
      return res.status(400).json({ error: 'invalid_exchange_request' });
    }
    const result = await pool.query(
      'DELETE FROM app_sessions WHERE code_hash=$1 AND installation_id=$2 AND expires_at>NOW() AND consumed_at IS NULL RETURNING installation_id',
      [hash(code), installationId],
    );
    if (!result.rowCount) return res.status(400).json({ error: 'invalid_or_expired_code' });
    return res.json({ session_token: issueSession(installationId) });
  } catch (e) {
    console.error('OAuth exchange failed', e);
    return res.status(500).json({ error: 'oauth_exchange_failed' });
  }
});
app.get('/v1/premium/status', auth, async (req, res) => {
  try {
    const membership = await syncLink(req.installationId);
    const row = await pool.query('SELECT is_connected,is_premium,tier_code,tier_name,entitlements,valid_until,last_verified_at FROM patreon_links WHERE installation_id=$1', [req.installationId]);
    if (!row.rowCount) return res.json({ patreon_connected: false, premium: false, entitlements: [] });
    const r = row.rows[0];
    res.json({ hub_level: membership?.hubLevel ?? 0, majlis: membership?.majlis ?? false, majlis_tier: membership?.majlisTierName ?? null, patreon_connected: r.is_connected, patreon_name: membership?.patreonName ?? null, patreon_image: membership?.patreonImage ?? null, premium: membership?.premium ?? r.is_premium, tier_code: membership?.tierCode ?? r.tier_code, tier_name: membership?.tierName ?? r.tier_name, entitlements: membership?.entitlements ?? r.entitlements ?? [], valid_until: r.valid_until, verified_at: r.last_verified_at });
  } catch (e) { console.error('Status check failed', e); res.status(503).json({ error: 'patreon_verification_unavailable' }); }
});
app.post('/v1/patreon/disconnect', auth, async (req, res) => {
  await pool.query('UPDATE patreon_links SET is_connected=FALSE,is_premium=FALSE,access_token_enc=\'\',refresh_token_enc=NULL,updated_at=NOW() WHERE installation_id=$1', [req.installationId]);
  res.json({ disconnected: true });
});
app.post('/v1/patreon/webhook', async (req, res) => {
  try {
    const raw = req.body;
    const signature = req.header('X-Patreon-Signature') || '';
    const expected = crypto.createHmac('md5', required('PATREON_WEBHOOK_SECRET')).update(raw).digest('hex');
    const a = Buffer.from(signature, 'hex'); const b = Buffer.from(expected, 'hex');
    if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) return res.status(401).send('bad signature');
    const eventType = req.header('X-Patreon-Event') || 'unknown';
    const payload = JSON.parse(raw.toString('utf8'));
    const memberId = payload?.data?.id;
    const userId = payload?.data?.relationships?.user?.data?.id;
    const eventKey = hash(`${eventType}:${memberId}:${JSON.stringify(payload).slice(0, 500)}`);
    await pool.query('INSERT INTO webhook_events(event_key,event_type) VALUES($1,$2) ON CONFLICT DO NOTHING', [eventKey, eventType]);
    if (userId) {
      const link = await pool.query('SELECT installation_id FROM patreon_links WHERE patreon_user_id=$1', [String(userId)]);
      for (const row of link.rows) await syncLink(row.installation_id);
    }
    res.status(200).send('ok');
  } catch (e) { console.error('Webhook processing failed', e); res.status(500).send('retry'); }
});

// ---------------------------------------------------------------------------
// Calendrier de sortie partagé (modifiable par l'administrateur).
// ---------------------------------------------------------------------------
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
function validSchedule(rows) {
  if (!Array.isArray(rows) || rows.length === 0 || rows.length > 200) return false;
  return rows.every(r => r && typeof r === 'object' && DATE_RE.test(String(r.releaseDate || ''))
    && !Number.isNaN(Date.parse(r.releaseDate)) && Array.isArray(r.eventIds)
    && r.eventIds.length <= 50 && r.eventIds.every(id => typeof id === 'string' && /^[a-z0-9_]{1,64}$/.test(id)));
}
async function requireAdmin(req, res, next) {
  try {
    const membership = await syncLink(req.installationId);
    if (!membership || !['creator', 'admin'].includes(membership.tierCode)) return res.status(403).json({ error: 'admin_only' });
    req.adminUserId = membership.userId;
    next();
  } catch (e) { console.error('Admin check failed', e); res.status(503).json({ error: 'admin_check_unavailable' }); }
}
app.get('/v1/app/schedule', async (_req, res) => {
  try {
    const r = await pool.query("SELECT value, updated_at FROM app_settings WHERE key='release_schedule'");
    res.set('Cache-Control', 'no-cache').json(r.rowCount ? { schedule: r.rows[0].value, updated_at: r.rows[0].updated_at } : { schedule: null });
  } catch (e) { console.error('Schedule read failed', e); res.status(503).json({ error: 'schedule_unavailable' }); }
});
app.put('/v1/admin/schedule', express.json({ limit: '256kb' }), auth, requireAdmin, async (req, res) => {
  try {
    const rows = req.body?.schedule;
    if (rows === null) {
      await pool.query("DELETE FROM app_settings WHERE key='release_schedule'");
      return res.json({ ok: true, schedule: null });
    }
    if (!validSchedule(rows)) return res.status(400).json({ error: 'invalid_schedule' });
    const clean = rows.map((r, i) => ({ ...r, week: Number(r.week) || i + 1, releaseDate: r.releaseDate, eventIds: r.eventIds }))
      .sort((a, b) => a.releaseDate.localeCompare(b.releaseDate));
    const r = await pool.query(`INSERT INTO app_settings(key,value,updated_at,updated_by) VALUES('release_schedule',$1,NOW(),$2)
      ON CONFLICT(key) DO UPDATE SET value=EXCLUDED.value, updated_at=NOW(), updated_by=EXCLUDED.updated_by RETURNING updated_at`,
      [JSON.stringify(clean), String(req.adminUserId || '')]);
    res.json({ ok: true, schedule: clean, updated_at: r.rows[0].updated_at });
  } catch (e) { console.error('Schedule save failed', e); res.status(500).json({ error: 'schedule_save_failed' }); }
});

// ---------------------------------------------------------------------------
// Mises à jour : dernière « Release » GitHub (dépôt public ou privé avec GITHUB_TOKEN).
// ---------------------------------------------------------------------------
const GITHUB_REPO = process.env.GITHUB_REPO || 'TheLastMessageStudio/seerah-timeline';
let latestCache = { at: 0, data: null };
function githubHeaders(extra = {}) {
  const h = { 'User-Agent': 'Seerah Timeline Update Check', Accept: 'application/vnd.github+json', ...extra };
  if (process.env.GITHUB_TOKEN) h.Authorization = `Bearer ${process.env.GITHUB_TOKEN}`;
  return h;
}
async function latestRelease() {
  if (latestCache.data && Date.now() - latestCache.at < 10 * 60_000) return latestCache.data;
  const r = await fetch(`https://api.github.com/repos/${GITHUB_REPO}/releases/latest`, { headers: githubHeaders() });
  if (r.status === 404) { latestCache = { at: Date.now(), data: { version: null } }; return latestCache.data; }
  if (!r.ok) throw new Error(`GitHub ${r.status}`);
  const rel = await r.json();
  const apk = (rel.assets || []).find(a => /\.apk$/i.test(a.name));
  const data = {
    version: String(rel.tag_name || '').replace(/^v/i, ''),
    name: rel.name || rel.tag_name,
    notes: String(rel.body || '').slice(0, 2000),
    published_at: rel.published_at,
    page_url: rel.html_url,
    asset_id: apk ? apk.id : null,
    public_download_url: apk ? apk.browser_download_url : null,
  };
  latestCache = { at: Date.now(), data };
  return data;
}
app.get('/v1/app/latest', async (req, res) => {
  try {
    const d = await latestRelease();
    if (!d.version) return res.json({ version: null });
    // Dépôt privé : le téléchargement passe par le serveur, qui détient le jeton.
    const base = `${req.protocol}://${req.get('host')}`;
    const download = d.asset_id ? (process.env.GITHUB_TOKEN ? `${base}/v1/app/download` : d.public_download_url) : d.page_url;
    res.json({ version: d.version, name: d.name, notes: d.notes, published_at: d.published_at, download_url: download });
  } catch (e) { console.error('Update check failed', e); res.status(503).json({ error: 'update_check_unavailable' }); }
});
app.get('/v1/app/download', async (_req, res) => {
  try {
    const d = await latestRelease();
    if (!d.asset_id) return d.page_url ? res.redirect(d.page_url) : res.status(404).send('Aucun APK publié.');
    if (!process.env.GITHUB_TOKEN) return res.redirect(d.public_download_url);
    const r = await fetch(`https://api.github.com/repos/${GITHUB_REPO}/releases/assets/${d.asset_id}`, {
      headers: libraryHeaders({ Accept: 'application/octet-stream' }), redirect: 'manual' });
    const location = r.headers.get('location');
    if (!location) throw new Error(`GitHub asset ${r.status}`);
    res.redirect(location);
  } catch (e) { console.error('Download failed', e); res.status(503).send('Téléchargement indisponible, réessaie plus tard.'); }
});

// ---------------------------------------------------------------------------
// Bibliothèque du site : fichiers (PDF, cartes…) rangés dans un
// dépôt GitHub PRIVÉ. Le serveur vérifie le niveau Patreon puis donne un lien
// temporaire (quelques minutes). Liste des fichiers : src/library.json.
// ---------------------------------------------------------------------------
const LIBRARY_REPO = process.env.LIBRARY_REPO || 'TheLastMessageOff/library-files';
// Clé en lecture seule du dépôt privé des fichiers (variable LIBRARY_GITHUB_TOKEN sur Render).
function libraryHeaders(extra = {}) {
  const h = { 'User-Agent': 'The Last Message Library', Accept: 'application/vnd.github+json', ...extra };
  const token = process.env.LIBRARY_GITHUB_TOKEN || process.env.GITHUB_TOKEN;
  if (token) h.Authorization = `Bearer ${token}`;
  return h;
}
const LIBRARY = JSON.parse(fs.readFileSync(new URL('./library.json', import.meta.url), 'utf8'));
// Lien de téléchargement temporaire fourni par GitHub pour un fichier du dépôt privé.
async function libraryDownloadUrl(name) {
  const r = await fetch(`https://api.github.com/repos/${LIBRARY_REPO}/contents/${encodeURIComponent(name)}`, {
    headers: libraryHeaders({ Accept: 'application/vnd.github.object' }) });
  if (r.status === 404) return null;
  if (!r.ok) throw new Error(`GitHub library ${r.status}`);
  const j = await r.json();
  return j.download_url || null;
}
app.get('/v1/library/catalog', (_req, res) => {
  res.set('Cache-Control', 'public, max-age=300').json({ items: Object.entries(LIBRARY).map(([id, x]) => ({ id, level: x.level })) });
});
app.post('/v1/library/link', auth, async (req, res) => {
  try {
    const id = String(req.body?.id || '');
    const item = Object.prototype.hasOwnProperty.call(LIBRARY, id) ? LIBRARY[id] : null;
    if (!item) return res.status(404).json({ error: 'unknown_item' });
    let level = 0;
    if (item.level > 0) {
      const membership = await syncLink(req.installationId);
      level = membership?.hubLevel ?? 0;
      if (level < item.level) return res.status(403).json({ error: 'tier_required', required_level: item.level, level });
    }
    if (item.source === 'release') {
      // Dernier APK publié sur GitHub (même source que la mise à jour dans l'application).
      const d = await latestRelease();
      if (!d.asset_id) return res.status(404).json({ error: 'file_not_uploaded' });
      const r = await fetch(`https://api.github.com/repos/${GITHUB_REPO}/releases/assets/${d.asset_id}`, {
        headers: libraryHeaders({ Accept: 'application/octet-stream' }), redirect: 'manual' });
      const apk = r.headers.get('location') || d.public_download_url;
      if (!apk) return res.status(404).json({ error: 'file_not_uploaded' });
      return res.set('Cache-Control', 'no-store').json({ url: apk, name: `SeerahTimeline-${d.version}.apk` });
    }
    const location = await libraryDownloadUrl(item.asset);
    if (!location) return res.status(404).json({ error: 'file_not_uploaded' });
    res.set('Cache-Control', 'no-store').json({ url: location, name: item.asset });
  } catch (e) { console.error('Library link failed', e); res.status(503).json({ error: 'library_unavailable' }); }
});

// ---------------------------------------------------------------------------
// Devlogs : les publications du Patreon, relues toutes les 30 minutes.
// Utilise la page publique du créateur (aucune clé nécessaire). Le contenu
// réservé aux membres reste sur Patreon : on ne montre que titre, date, image
// et accroche, avec le lien vers la publication.
// ---------------------------------------------------------------------------
let devlogCache = { at: 0, items: [] };
function stripHtml(html) {
  return String(html || '').replace(/<[^>]+>/g, ' ').replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&').replace(/&#39;/g, "'").replace(/&quot;/g, '"').replace(/\s+/g, ' ').trim();
}
async function loadDevlogs() {
  if (devlogCache.items.length && Date.now() - devlogCache.at < 30 * 60_000) return devlogCache.items;
  const items = [];
  let url = 'https://www.patreon.com/api/posts?' + new URLSearchParams({
    'filter[campaign_id]': String(process.env.PATREON_CAMPAIGN_ID || ''),
    'filter[contains_exclusive_posts]': 'true', 'filter[is_draft]': 'false', sort: '-published_at',
    'fields[post]': 'title,published_at,url,teaser_text,content,image,is_public,current_user_can_view,min_cents_pledged_to_view,post_type',
    'page[count]': '20', 'json-api-version': '1.0',
  }).toString();
  for (let page = 0; page < 5 && url; page++) {
    const r = await fetch(url, { headers: { 'User-Agent': 'Mozilla/5.0 (The Last Message site)', Accept: 'application/vnd.api+json' } });
    if (!r.ok) throw new Error(`Patreon posts ${r.status}`);
    const j = await r.json();
    for (const p of j.data || []) {
      const a = p.attributes || {};
      if (!a.title) continue;
      // Sans connexion, Patreon ne renvoie pas toujours is_public : une publication
      // lisible par un visiteur anonyme (current_user_can_view) est publique.
      const open = (a.is_public === true || a.current_user_can_view === true) ? true
        : (a.current_user_can_view === false || Number(a.min_cents_pledged_to_view) > 0) ? false : null;
      const text = stripHtml(a.teaser_text || (open ? a.content : ''));
      items.push({
        id: p.id, title: a.title, date: a.published_at, url: a.url,
        image: a.image?.large_url || a.image?.url || null,
        excerpt: text.length > 220 ? text.slice(0, 217).trimEnd() + '…' : text,
        public: open,
      });
    }
    url = j.links?.next || null;
  }
  devlogCache = { at: Date.now(), items };
  return items;
}
app.get('/v1/devlogs', async (req, res) => {
  try {
    const all = await loadDevlogs();
    const limit = Math.min(Math.max(parseInt(req.query.limit, 10) || all.length, 1), 100);
    res.set('Cache-Control', 'public, max-age=600').json({ items: all.slice(0, limit), total: all.length });
  } catch (e) {
    console.error('Devlogs failed', e);
    res.set('Cache-Control', 'no-store').status(503).json({ items: devlogCache.items, error: 'patreon_unavailable' });
  }
});

app.listen(PORT, () => console.log(`Seerah Patreon API listening on ${PORT}`));
