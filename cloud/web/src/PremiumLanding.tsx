export function PremiumLanding() {
  return (
    <main className="subscription-screen">
      <section className="subscription-card">
        <img className="brand-mark" src="/logo.png" alt="Quolivra" />
        <h1>Quolivra Premium</h1>
        <p>
          Open your cloud library, saved reading progress, notes and highlights
          from any browser.
        </p>
        <p>
          Create a web account and ask the Quolivra operator to activate Premium
          for your email during the preview.
        </p>
        <div className="premium-actions">
          <a className="button primary" href="/?auth=register">
            Create a web account
          </a>
          <a className="button" href="/">
            Sign in
          </a>
        </div>
        <p>
          The free mobile app keeps its library on your device. Mobile sync is
          planned.
        </p>
      </section>
    </main>
  );
}
