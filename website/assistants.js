// The Allow page (/connect) and the list of connected AI assistants (/connections).
// Supabase Auth sends people to /connect?authorization_id=... when an assistant wants to use their account.
// The sign-in is kept in memory only, so closing the page ends it.
(() => {
  const local = location.hostname === '127.0.0.1';   // for testing against a local copy
  const API = local ? location.origin : 'https://vsojkfwuoukmqpkimkos.supabase.co';
  const KEY = 'sb_publishable_bA9d2wMkQWxA79SZiQD6Kw__b5q8v2m';   // public: it only names the project
  const APPLE_ID = 'com.roopesh.togetherwhere.web';   // the Services ID in the Apple developer account
  // Where each assistant we know takes people back to. Gemini's host is shared with other companies' apps, so the path matters.
  const KNOWN = [
    'https://claude.ai/api/mcp/auth_callback',
    'https://claude.com/api/mcp/auth_callback',
    'https://chatgpt.com/connector/oauth/',
    'https://chatgpt.com/connector_platform_oauth_redirect',
    'https://oauth-redirect.googleusercontent.com/r/user_bound_custom-mcp-',   // Gemini
    'https://agent.meta.ai/api/hatch/oauth/callback',   // Muse
    'https://grok.com/connectors-oauth-exchange-code',
    'https://www.perplexity.ai/rest/connections/oauth_callback',
    'https://callback.mistral.ai/v1/integrations_auth/oauth2_callback',
  ];
  const TROUBLE = 'Something went wrong. Check your connection and try again.';
  const $ = (id) => document.getElementById(id);
  const request = new URLSearchParams(location.search).get('authorization_id');
  const allowing = !!$('allow');
  let token = null;

  async function call(method, path, body) {
    const answer = await fetch(API + path, {
      method,
      headers: { apikey: KEY, 'Content-Type': 'application/json', ...(token && { Authorization: 'Bearer ' + token }) },
      body: body && JSON.stringify(body),
    });
    const data = await answer.json().catch(() => null);
    if (!answer.ok) throw Object.assign(new Error('refused'), { status: answer.status });
    return data;
  }

  function show(id) {
    for (const part of document.querySelectorAll('.ai > section')) part.hidden = part.id !== id;
    $('wait').hidden = true;
    $('bad').hidden = true;
    $(id).querySelector('h1').focus();
  }
  function complain(text) {
    $('bad').textContent = text;
    $('bad').hidden = false;
  }

  // Sign in with Apple. Apple gets a scrambled one-time number, and Supabase checks it against the real one.
  const hex = (bytes) => [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, '0')).join('');
  async function askForSignIn() {
    show('signin');
    const nonce = hex(crypto.getRandomValues(new Uint8Array(16)));
    const scrambled = hex(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(nonce)));
    $('appleid-signin').dataset.color = matchMedia('(prefers-color-scheme: dark)').matches ? 'white' : 'black';
    if (!window.AppleID) {
      await new Promise((done, failed) => {
        document.head.append(Object.assign(document.createElement('script'), {
          src: 'https://appleid.cdn-apple.com/appleauth/static/jsapi/appleid/1/en_US/appleid.auth.js', onload: done, onerror: failed,
        }));
      });
    }
    signedIn = async (event) => {
      try {
        const session = await call('POST', '/auth/v1/token?grant_type=id_token', {
          provider: 'apple', id_token: event.detail.authorization.id_token, nonce,
        });
        token = session.access_token;
        $('who').textContent = session.user.email || 'your Apple account';
        await (allowing ? showRequest() : showList());
      } catch { complain(TROUBLE); }
    };
    AppleID.auth.init({ clientId: APPLE_ID, redirectURI: location.origin + location.pathname, usePopup: true, nonce: scrambled });
  }
  let signedIn = () => {};
  document.addEventListener('AppleIDSignInOnSuccess', (event) => signedIn(event));
  document.addEventListener('AppleIDSignInOnFailure', (event) => {
    if (event.detail?.error !== 'popup_closed_by_user') complain('Apple couldn’t sign you in. Try again.');
  });
  async function signOut() {
    const leaving = call('POST', '/auth/v1/logout?scope=local').catch(() => {});
    await leaving;
    token = null;
  }

  // The Allow page
  function goBack(address) {
    const scheme = new URL(address).protocol;
    if (['javascript:', 'data:', 'blob:', 'file:'].includes(scheme)) { show('gone'); return; }
    location.assign(address);
  }
  async function showRequest() {
    const set = await call('GET', '/rest/v1/age_checks?select=country');
    if (!set.length) { await signOut(); show('setup'); return; }
    let asked;
    try {
      asked = await call('GET', '/auth/v1/oauth/authorizations/' + encodeURIComponent(request));
    } catch (error) {
      if (error.status === 400 || error.status === 404) { await signOut(); show('gone'); return; }
      throw error;
    }
    if (asked.redirect_url) { goBack(asked.redirect_url); return; }   // allowed before, and still connected
    // Anyone can register an assistant under any name, so say where the answer goes unless we know it
    const back = new URL(asked.redirect_uri);
    const here = ['localhost', '127.0.0.1', '[::1]'].includes(back.hostname);
    $('name').textContent = (asked.client.name || 'an AI assistant').slice(0, 40);
    $('host').textContent = here ? 'this app on your computer' : back.hostname || back.protocol.replace(':', '');
    $('unknown').hidden = KNOWN.some((address) => (back.origin + back.pathname).startsWith(address));
    show('allow');
  }
  async function answer(action) {
    $('yes').disabled = $('no').disabled = true;
    try {
      const { redirect_url } = await call('POST', `/auth/v1/oauth/authorizations/${encodeURIComponent(request)}/consent`, { action });
      await signOut();
      goBack(redirect_url);
    } catch (error) {
      $('yes').disabled = $('no').disabled = false;
      if (error.status) { await signOut(); show('gone'); } else complain(TROUBLE);
    }
  }

  // The list
  async function showList() {
    const grants = await call('GET', '/auth/v1/user/oauth/grants');
    $('none').hidden = grants.length > 0;
    $('grants').replaceChildren(...grants.map(({ client, granted_at }) => {
      const row = document.createElement('li');
      const name = (client.name || 'AI assistant').slice(0, 40);
      const since = new Date(granted_at).toLocaleDateString('en-US', { month: 'long', day: 'numeric', year: 'numeric' });
      const words = document.createElement('div');
      words.append(Object.assign(document.createElement('b'), { textContent: name }),
        Object.assign(document.createElement('span'), { className: 'muted small', textContent: 'Since ' + since }));
      const button = Object.assign(document.createElement('button'), { className: 'btn soft', type: 'button', textContent: 'Disconnect' });
      button.setAttribute('aria-label', 'Disconnect ' + name);
      button.addEventListener('click', async () => {
        button.disabled = true;
        try {
          await call('DELETE', '/auth/v1/user/oauth/grants?client_id=' + encodeURIComponent(client.id));
          await showList();
          $('said').textContent = name + ' is disconnected.';
        } catch { button.disabled = false; complain(TROUBLE); }
      });
      row.append(words, button);
      return row;
    }));
    show('list');
  }

  $('other').addEventListener('click', async () => { await signOut(); start(); });
  if (allowing) {
    $('yes').addEventListener('click', () => answer('approve'));
    $('no').addEventListener('click', () => answer('deny'));
  } else {
    $('copy').addEventListener('click', async () => {
      try { await navigator.clipboard.writeText($('address').textContent); $('copy').textContent = 'Copied'; }
      catch { getSelection().selectAllChildren($('address')); }
    });
  }
  function start() {
    if (allowing && !request) { show('gone'); return; }
    askForSignIn().catch(() => complain('Apple’s sign-in didn’t load. Check your connection and try again.'));
  }
  start();
})();
