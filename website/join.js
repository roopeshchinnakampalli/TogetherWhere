// Invite links look like /join/ABC234.
(() => {
  const VALID = /^[ABCDEFGHJKMNPQRSTUVWXYZ2-9]{6}$/; // the letters and numbers the app uses in codes
  const $ = (id) => document.getElementById(id);
  const clean = (s) => s.replace(/[\s-]/g, '').toUpperCase();

  function show(code) {
    $('code').replaceChildren(...[...code].map((c) => Object.assign(document.createElement('span'), { textContent: c })));
    $('code').setAttribute('aria-label', 'Code ' + [...code].join(' '));
    $('open').href = 'togetherwhere://join/' + code;
    $('ask').hidden = true;
    $('got').hidden = false;
  }

  function complain(text) {
    $('bad').textContent = text;
    $('bad').hidden = false;
    $('typed').setAttribute('aria-invalid', 'true');
  }

  $('form').addEventListener('submit', (e) => {
    e.preventDefault();
    const code = clean($('typed').value);
    if (!VALID.test(code)) {
      complain('That isn’t an invite code. Codes have six letters and numbers, and never use I, L, O, 0 or 1.');
      $('typed').focus();
      return;
    }
    history.replaceState(null, '', '/join/' + code);
    show(code);
    $('got').querySelector('h1').focus();
  });

  let fromLink = location.pathname.split('/')[2] || '';
  try { fromLink = decodeURIComponent(fromLink); } catch { /* a broken link: treated as a wrong code below */ }
  const code = clean(fromLink);
  if (VALID.test(code)) show(code);
  else if (code) complain('The code in this link doesn’t look right. Ask your friend to send it again, or type it here.');
})();
