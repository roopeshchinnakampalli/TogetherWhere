// Sends a copy of each message to support@togetherwhere.com on to a personal address.
// Resend calls this when a message arrives. The message itself stays in the Resend inbox.
//
// Kept as secrets in Vercel, never here: RESEND_API_KEY, RESEND_WEBHOOK_SECRET, FORWARD_TO
import { createHmac, timingSafeEqual } from 'node:crypto';

const INBOX = 'adbfa4f9-2246-441a-99c0-c178b1325ffd'; // support@togetherwhere.com

// Only Resend knows the secret, so a matching signature proves the call is really from Resend
function isFromResend(headers, body) {
  const id = headers.get('svix-id'), time = headers.get('svix-timestamp');
  if (!id || !time || !(Math.abs(Date.now() / 1000 - Number(time)) < 300)) return false;
  const key = Buffer.from(process.env.RESEND_WEBHOOK_SECRET.replace('whsec_', ''), 'base64');
  const right = createHmac('sha256', key).update(`${id}.${time}.${body}`).digest();
  return (headers.get('svix-signature') ?? '').split(' ').some((part) => {
    const given = Buffer.from(part.replace('v1,', ''), 'base64');
    return part.startsWith('v1,') && given.length === right.length && timingSafeEqual(given, right);
  });
}

export async function POST(request) {
  const { RESEND_API_KEY, RESEND_WEBHOOK_SECRET, FORWARD_TO } = process.env;
  if (!RESEND_API_KEY || !RESEND_WEBHOOK_SECRET || !FORWARD_TO) {
    console.error('forward-mail: a secret is missing');
    return new Response('Not set up', { status: 500 });
  }
  const body = await request.text();
  if (!isFromResend(request.headers, body)) return new Response('Bad signature', { status: 401 });

  const { type, data } = JSON.parse(body);
  if (type !== 'inbox.email.received' || data.inbox_id !== INBOX) return new Response('Ignored');
  if (data.thread?.folder === 'spam') return new Response('Ignored');
  // A reply to a forwarded copy lands in the inbox again. Sending it back would go round in circles.
  if (String(data.email?.from).toLowerCase().includes(FORWARD_TO.toLowerCase())) return new Response('Ignored');

  const sent = await fetch(
    `https://api.resend.com/inboxes/${INBOX}/threads/${encodeURIComponent(data.thread_id)}/emails/${encodeURIComponent(data.email_id)}/forward`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${RESEND_API_KEY}`,
        'Content-Type': 'application/json',
        'Idempotency-Key': `forward-${data.email_id}`, // so that a second call can't send a second copy
      },
      body: JSON.stringify({
        to: [FORWARD_TO],
        text: 'New message to support@togetherwhere.com. To answer it, open https://resend.com/inboxes. A reply to this copy won’t reach the sender.',
      }),
    },
  );
  if (!sent.ok) {
    // Resend tries again later when it gets an error. Nothing from the message is logged.
    console.error('forward-mail: Resend answered', sent.status);
    return new Response('Not forwarded', { status: 502 });
  }
  return new Response('Forwarded');
}
