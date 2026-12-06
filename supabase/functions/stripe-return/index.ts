// stripe-return: a minimal landing page shown in the browser after Stripe
// Checkout or the Customer Portal. The app is the source of truth via the
// webhook, so this page only tells the user to return to the app.

const MESSAGES: Record<string, { title: string; body: string }> = {
  success: {
    title: "PAYMENT RECEIVED",
    body:
      "Your Atelier Pro subscription is being activated. Return to the app and refresh — it may take a few seconds.",
  },
  cancelled: {
    title: "CHECKOUT CANCELLED",
    body: "No charge was made. You can close this tab and return to Atelier.",
  },
  portal: {
    title: "BILLING UPDATED",
    body:
      "Your changes were saved. Return to the app and refresh to see your current plan.",
  },
};

Deno.serve((req) => {
  const url = new URL(req.url);
  const status = url.searchParams.get("status") ?? "";
  const message = MESSAGES[status] ?? {
    title: "RETURN TO ATELIER",
    body: "You can close this tab and return to the app.",
  };

  const html = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Atelier — ${message.title}</title>
<style>
  :root { color-scheme: light; }
  body {
    margin: 0;
    min-height: 100vh;
    display: grid;
    place-items: center;
    background: #FDF1D6;
    color: #000;
    font-family: "Space Grotesk", "Helvetica Neue", Arial, sans-serif;
    padding: 24px;
  }
  .card {
    width: 100%;
    max-width: 420px;
    background: #fff;
    border: 3px solid #000;
    box-shadow: 8px 8px 0 #000;
    padding: 28px 24px;
  }
  h1 {
    font-size: 22px;
    letter-spacing: 1px;
    margin: 0 0 14px;
  }
  p {
    font-family: "Plus Jakarta Sans", "Helvetica Neue", Arial, sans-serif;
    font-size: 15px;
    line-height: 1.5;
    margin: 0;
  }
  .tag {
    display: inline-block;
    margin-top: 20px;
    background: #00875A;
    color: #fff;
    font-size: 11px;
    font-weight: 700;
    letter-spacing: 1px;
    padding: 6px 10px;
    border: 2px solid #000;
  }
</style>
</head>
<body>
  <main class="card">
    <h1>${message.title}</h1>
    <p>${message.body}</p>
    <span class="tag">ATELIER</span>
  </main>
</body>
</html>`;

  return new Response(html, {
    headers: {
      "Content-Type": "text/html; charset=utf-8",
      "Cache-Control": "no-store",
    },
  });
});
