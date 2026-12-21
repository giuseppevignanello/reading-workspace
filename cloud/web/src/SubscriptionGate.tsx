import { useState } from 'react';
import { api } from './api';
import type { User } from './types';

export function SubscriptionGate({ user, onChange }: { user: User; onChange: (user: User | null) => void }) {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  async function action(work: () => Promise<void>) {
    setBusy(true);
    setError('');
    try { await work(); } catch (e) { setError((e as Error).message); } finally { setBusy(false); }
  }
  async function exportData() {
    const data = await api('export');
    const url = URL.createObjectURL(new Blob([JSON.stringify(data)], { type: 'application/json' }));
    const link = document.createElement('a');
    link.href = url;
    link.download = 'quolivra.json';
    link.click();
    URL.revokeObjectURL(url);
  }
  return (
    <main className="subscription-screen">
      <section className="subscription-card">
        <p className="eyebrow">QUOLIVRA</p>
        <h1>Cloud workspace requires a subscription</h1>
        <p>You are signed in as {user.email}. Activate Premium to use the web workspace.</p>
        <p>Trials and promotional subscriptions have the same cloud access during their active period.</p>
        {error && <p role="alert">{error}</p>}
        {user.entitlement.checkout_available ? <button disabled={busy} onClick={() => action(async () => {
          const session = await api<{ url: string }>('billing/checkout', 'POST', { request_id: crypto.randomUUID() });
          window.location.assign(session.url);
        })}>Start cloud subscription</button> : (
          <p>Ask the Quolivra operator to activate Premium for your email, then check your subscription below.</p>
        )}
        <button disabled={busy} onClick={() => action(async () => onChange(await api<User>('me')))}>Check subscription / resume</button>
        {user.entitlement.provider === 'stripe' && <button disabled={busy} onClick={() => action(async () => {
          const portal = await api<{ url: string }>('billing/portal', 'POST');
          window.location.assign(portal.url);
        })}>Manage Stripe subscription</button>}
        {user.entitlement.manage_url && <a href={user.entitlement.manage_url}>Manage subscription</a>}
        <button disabled={busy} onClick={() => action(exportData)}>Export retained cloud data</button>
        <button disabled={busy} onClick={() => action(async () => { await api('auth/logout', 'POST'); onChange(null); })}>Sign out</button>
        <p>Renewal cancellation keeps access until expiry. Cloud content is retained for recovery for 90 days after expiry.</p>
      </section>
    </main>
  );
}
