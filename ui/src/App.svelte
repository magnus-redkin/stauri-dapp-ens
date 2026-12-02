<script>
  // An ENS name purchase, requested from Stauri.
  //
  // Two domains, one screen: `name.eth` comes from the ENS controller and is
  // paid in ETH, `name.stateofus.eth` from the Status registrar and paid in
  // SNT. The plugin names the intent and shows what came back; the account, the
  // password and every transaction stay in the application.
  import { call } from './bridge.js';

  let name = $state('stauri');
  let years = $state(1);
  /** `eth` or `stateofus`. The Status name is what Stauri itself can register. */
  let domain = $state('stateofus');
  let quote = $state(null);
  let error = $state('');
  let checking = $state(false);
  let requestId = $state('');
  let request = $state(null);
  let timer = 0;

  const suffix = $derived(domain === 'stateofus' ? '.stateofus.eth' : '.eth');
  const currency = $derived(domain === 'stateofus' ? 'SNT' : 'ETH');
  /** The Status registrar takes a year at a time; the term is the controller's. */
  const term = $derived(domain === 'stateofus' ? 1 : years);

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
      quote = await call('ens_quote', { name, years: term, domain });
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
      const answer = await call('ens_register_request', {
        name,
        years: term,
        domain,
      });
      requestId = answer.id;
      startPolling();
    } catch (e) {
      error = String(e.message ?? e);
    }
  }

  /** Switching the domain invalidates everything read for the other one. */
  function switchDomain() {
    quote = null;
    error = '';
    request = null;
    requestId = '';
    clearInterval(timer);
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
      case 'registering': return 'Sending the transaction…';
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
      <span>Domain</span>
      <select bind:value={domain} onchange={switchDomain} aria-label="Domain">
        <option value="eth">.eth</option>
        <option value="stateofus">.stateofus.eth</option>
      </select>
    </label>

    <label>
      <span>Name</span>
      <div class="row">
        <input bind:value={name} placeholder="stauri" aria-label="Name" />
        <span class="suffix">{suffix}</span>
      </div>
    </label>

    <label>
      <span>Years</span>
      <select bind:value={years} aria-label="Years" disabled={domain === 'stateofus'}>
        {#each [1, 2, 3, 5, 10] as option}
          <option value={option}>{option}</option>
        {/each}
      </select>
      {#if domain === 'stateofus'}
        <span class="note">Registered for a year; renew later.</span>
      {/if}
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
        <strong>{name}{suffix}</strong>
        {#if quote.available}<span class="ok">is available</span>{:else}<span class="bad">is taken</span>{/if}
      </p>

      {#if domain === 'stateofus'}
        {#if !quote.available && quote.owner}
          <p class="muted">Owner: <span class="mono">{quote.owner}</span></p>
        {/if}
        {#if quote.price !== null && quote.price !== undefined}
          <p>Price: <span class="mono">{ether(quote.price)} {currency}</span>.</p>
        {:else}
          <p class="muted">The price is read in Stauri for the paying account, once you confirm.</p>
        {/if}
        <p class="muted">
          Paid in SNT through the wallet router; the payment and the signature happen in
          Stauri, after the password.
        </p>
        <button class="primary" onclick={register} disabled={!quote.available}>
          Register
        </button>
      {:else}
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
      {/if}
    </section>
  {/if}

  {#if request}
    <section class="request">
      <p><strong>{statusText(request.state)}</strong></p>
      {#if request.domain === 'stateofus'}
        <p class="muted">The name is recorded in the profile and pushed to contacts after it is on chain.</p>
      {:else if request.ready_at > 0 && request.state === 'waiting'}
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
