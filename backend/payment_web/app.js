const form = document.querySelector('#payment-form');
const pay = document.querySelector('#pay');
const notice = document.querySelector('#notice');
const result = document.querySelector('#result');
const title = document.querySelector('#result-title');
const resultText = document.querySelector('#result-text');

function showConnection({version, cipher, client_ip: clientIp}) {
  document.querySelector('#tls-version').textContent = version.replace('v', ' ');
  document.querySelector('#cipher').textContent = cipher;
  document.querySelector('#client-ip').textContent = clientIp ?? 'Indisponible';
}

function showOrder(order) {
  const price = new Intl.NumberFormat('fr-FR', {style: 'currency', currency: order.currency});
  document.querySelector('#product-name').textContent = order.name;
  document.querySelector('#total').textContent = price.format(order.amount_cents / 100);
}

async function readJson(url, options) {
  const response = await fetch(url, options);
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  return response.json();
}

async function loadConnection() {
  try {
    const connection = await readJson('/api/connexion');
    showConnection(connection.tls);
    showOrder(connection.commande);
    notice.textContent = 'Les données de test transitent dans le canal HTTPS.';
    pay.disabled = false;
  } catch {
    notice.textContent = 'Connexion HTTPS indisponible. Recharge la page pour réessayer.';
    document.querySelector('#tls-version').textContent = 'Indisponible';
  }
}

form.addEventListener('submit', async (event) => {
  event.preventDefault();
  if (pay.disabled) return;
  const payload = {carte_demo: new FormData(form).get('carte_demo')};
  pay.disabled = true;
  result.hidden = true;
  notice.textContent = 'Paiement de démonstration en cours…';
  try {
    const response = await readJson('/api/paiement', {
      method: 'POST',
      headers: {'Content-Type': 'application/json'},
      body: JSON.stringify(payload),
    });
    const approved = response.statut === 'accepte';
    showConnection(response.tls);
    result.classList.toggle('declined', !approved);
    title.textContent = approved ? 'Paiement accepté' : 'Paiement refusé';
    resultText.textContent = approved
      ? `Reçu de démonstration ${response.reference}. Aucun débit.`
      : 'Ce scénario simule un refus de la banque. Tu peux essayer la carte 4242.';
    document.querySelector('#request-data').textContent = JSON.stringify(payload, null, 2);
    notice.textContent = '';
    result.hidden = false;
    title.focus();
  } catch {
    notice.textContent = 'Le serveur n’a pas répondu. Réessaie dans quelques instants.';
  } finally {
    pay.disabled = false;
  }
});

loadConnection();
