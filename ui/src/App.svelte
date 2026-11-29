<script>
  // An .eth name purchase, requested from Stauri.
  //
  // The plugin names the intent and shows what came back; the account, the
  // password and both transactions stay in the application.
  let name = $state('stauri');
  let years = $state(1);
  let quote = $state(null);
  let error = $state('');
  let checking = $state(false);
  let requestId = $state('');
  let request = $state(null);
  let timer = 0;

  async function call(fn, payload) {
    const res = await fetch('api/call', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ function: fn, input: JSON.stringify(payload) }),
    });
    const body = await res.json();
    if (!res.ok || (body && body.error)) {
      throw new Error(body && body.error ? body.error : `HTTP ${res.status}`);
    }
    return body;
  }

  function ether(wei) {
    try {
      const value = BigInt(wei);
      const whole = value / 10n ** 18n;
      const fraction = (value % 10n ** 18n).toString().padStart(18, '0').slice(0, 6).replace(/0+$/, '');
      return fraction ? `${whole}.${fraction}` : `${whole}`;
    } catch {
      return '—';
    }
  }

  async function check() {
    checking = true;
    error = '';
    quote = null;
    try {
      quote = await call('ens_quote', { name, years });
    } catch (e) {
      error = String(e.message ?? e);
    } finally {
      checking = false;
    }
  }

  async function register() {
    error = '';
    request = null;
    try {
      const answer = await call('ens_register_request', { name, years });
      requestId = answer.id;
      startPolling();
    } catch (e) {
      error = String(e.message ?? e);
    }
  }

  function startPolling() {
    clearInterval(timer);
    poll();
    timer = setInterval(poll, 2000);
  }

  async function poll() {
    if (!requestId) return;
    try {
      request = await call('ens_request_status', { id: requestId });
      if (['done', 'failed', 'cancelled'].includes(request.state)) {
        clearInterval(timer);
      }
    } catch (e) {
      error = String(e.message ?? e);
      clearInterval(timer);
    }
  }

  function statusText(state) {
    switch (state) {
      case 'awaiting': return 'Confirm the purchase in Stauri.';
      case 'committing': return 'Sending the commitment…';
      case 'waiting': return 'Waiting for the commitment to age before register.';
      case 'registering': return 'Sending register…';
      case 'done': return 'Done: the name is yours.';
      case 'failed': return 'The purchase failed.';
      case 'cancelled': return 'Cancelled.';
      default: return state;
    }
  }

  check();
</script>

<main>
  <h1>ENS</h1>

  <section class="form">
    <label>
      <span>Name</span>
      <div class="row">
        <input bind:value={name} placeholder="stauri" aria-label="Name" />
        <span class="suffix">.eth</span>
      </div>
    </label>

    <label>
      <span>Years</span>
      <select bind:value={years} aria-label="Years">
        {#each [1, 2, 3, 5, 10] as option}
          <option value={option}>{option}</option>
        {/each}
      </select>
    </label>

    <button class="primary" onclick={check} disabled={checking}>
      {checking ? 'Checking…' : 'Check price'}
    </button>
  </section>

  {#if error}
    <p class="error">{error}</p>
  {/if}

  {#if quote}
    <section class="quote">
      <p>
        <strong>{name}.eth</strong>
        {#if quote.available}<span class="ok">is available</span>{:else}<span class="bad">is taken</span>{/if}
      </p>
      <p>Rent for {years} year(s): <span class="mono">{ether(quote.rent)} ETH</span>{#if BigInt(quote.premium) > 0n} (premium <span class="mono">{ether(quote.premium)} ETH</span>){/if}.</p>
      {#if !quote.controller_ok}
        <p class="warning">
          BaseRegistrar does not authorize the controller: register() is rejected in
          the contract, for every client. Nothing can be bought until that changes.
        </p>
      {/if}
      <button class="primary" onclick={register} disabled={!quote.available || !quote.controller_ok}>
        Register
      </button>
    </section>
  {/if}

  {#if request}
    <section class="request">
      <p><strong>{statusText(request.state)}</strong></p>
      {#if request.ready_at > 0 && request.state === 'waiting'}
        <p class="muted">Commit is on chain; register goes out after the controller's minimum age.</p>
      {/if}
      {#if request.error}<p class="error">{request.error}</p>{/if}
      {#if request.tx}<p class="muted mono">tx {request.tx}</p>{/if}
    </section>
  {/if}

  <p class="hint">
    The account and the password are entered in Stauri, not here: the sandbox never
    sees them. Mainnet only.
  </p>
</main>
