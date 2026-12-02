<script>
  // Buying an ENS name, requested from Stauri.
  //
  // The screen is a three-step flow, one step per button: check the name,
  // check what it costs, register. Nothing is looked up before the user asks —
  // an automatic check on mount answers for an empty name and leaves a verdict
  // on screen that belongs to no name at all.
  //
  // Two domains share the flow: `name.eth` comes from the ENS controller and is
  // paid in ETH; `name.stateofus.eth` from the Status registrar and paid in SNT.
  // The account, the password and every transaction stay in the application.
  import { call } from './bridge.js';

  /** Empty on purpose: the placeholder shows the shape, the user types a name. */
  let name = $state('');
  let years = $state(1);
  /** `eth` or `stateofus`. The Status name is what Stauri itself can register. */
  let domain = $state('stateofus');
  let quote = $state(null);
  let error = $state('');
  let checking = $state(false);
  /** `idle` → `checked` (a name was looked up) → `priced` (its cost was shown). */
  let stage = $state('idle');
  let requestId = $state('');
  let request = $state(null);
  let timer = 0;

  const suffix = $derived(domain === 'stateofus' ? '.stateofus.eth' : '.eth');
  const currency = $derived(domain === 'stateofus' ? 'SNT' : 'ETH');
  /** The Status registrar takes a year at a time; the term is the controller's. */
  const term = $derived(domain === 'stateofus' ? 1 : years);
  const canCheck = $derived(name.trim().length >= 3 && !checking);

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

  /**
   * Forgets everything read for the previous name.
   *
   * Called on every edit: without it a verdict for one name would stay on
   * screen while the field shows another, which is the one thing this screen
   * must never do.
   */
  function reset() {
    quote = null;
    stage = 'idle';
    error = '';
    request = null;
    requestId = '';
    clearInterval(timer);
  }

  /**
   * Enter in the name field walks the flow forward.
   *
   * The field keeps the focus while the steps appear, so the natural gesture is
   * to press Enter again rather than to reach for the mouse: the first press
   * checks the name, the next one reveals the price.
   */
  function onNameKeydown(event) {
    if (event.key !== 'Enter') return;
    event.preventDefault();
    if (stage === 'idle') {
      void checkName();
    } else if (stage === 'checked' && quote?.available) {
      checkPrice();
    }
  }

  async function checkName() {
    if (!canCheck) return;
    reset();
    checking = true;
    error = '';
    try {
      quote = await call('ens_quote', { name, years: term, domain });
      stage = 'checked';
    } catch (e) {
      error = String(e.message ?? e);
    } finally {
      checking = false;
    }
  }

  /**
   * Reveals the cost of the name that was just checked.
   *
   * `.eth` already came with its rent in the check — the price is one call for
   * this registrar. For `.stateofus.eth` the router's price needs the paying
   * account, so it is read in Stauri's confirmation dialog, where the account
   * is known; this step says so instead of guessing a number.
   */
  function checkPrice() {
    if (!quote?.available) return;
    stage = 'priced';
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
      case 'checking': return 'Reading the price and the route…';
      case 'committing': return 'Sending the commitment…';
      case 'waiting': return 'Waiting for the commitment to age before register.';
      case 'registering': return 'Sending the transaction…';
      case 'done': return 'Done: the name is yours.';
      case 'failed': return 'The purchase failed.';
      case 'cancelled': return 'Cancelled.';
      default: return state;
    }
  }
</script>

<main>
  <h1>ENS</h1>

  <section class="form">
    <label>
      <span>Domain</span>
      <select
        bind:value={domain}
        onchange={reset}
        aria-label="Domain"
      >
        <option value="stateofus">.stateofus.eth</option>
        <option value="eth">.eth</option>
      </select>
    </label>

    <label>
      <span>Name</span>
      <div class="row">
        <input
          bind:value={name}
          oninput={reset}
          onkeydown={onNameKeydown}
          placeholder="stauri"
          aria-label="Name"
          autocapitalize="off"
          spellcheck="false"
          enterkeyhint="go"
        />
        <span class="suffix">{suffix}</span>
      </div>
    </label>

    {#if domain === 'eth'}
      <label>
        <span>Years</span>
        <select bind:value={years} onchange={reset} aria-label="Years">
          {#each [1, 2, 3, 5, 10] as option}
            <option value={option}>{option}</option>
          {/each}
        </select>
      </label>
    {:else}
      <p class="note">Registered for a year; renew later.</p>
    {/if}

    {#if stage === 'idle'}
      <button class="primary" onclick={checkName} disabled={!canCheck}>
        {checking ? 'Checking…' : 'Check name'}
      </button>
    {/if}
  </section>

  {#if error}
    <p class="error">{error}</p>
  {/if}

  {#if stage !== 'idle' && quote}
    <section class="quote">
      <p>
        <strong>{name.trim()}{suffix}</strong>
        {#if quote.available}<span class="ok">is available</span>{:else}<span class="bad">is taken</span>{/if}
      </p>

      {#if !quote.available}
        {#if quote.owner}
          <p class="muted">Owner: <span class="mono">{quote.owner}</span></p>
        {/if}
        <button class="ghost" onclick={reset}>Try another name</button>
      {:else}
        {#if stage === 'checked'}
          <button class="primary" onclick={checkPrice}>Check price</button>
        {:else}
          {#if domain === 'stateofus'}
            <p class="muted">
              The price is in SNT and is read in Stauri for the paying account, once you
              confirm: the wallet router quotes it for that address.
            </p>
            <p class="muted">
              Paid through the wallet router; the payment and the signature happen in
              Stauri, after the password.
            </p>
          {:else}
            <p>
              Rent for {years} year(s): <span class="mono">{ether(quote.rent)} ETH</span>{#if BigInt(quote.premium) > 0n} (premium <span class="mono">{ether(quote.premium)} ETH</span>){/if}.
            </p>
            {#if !quote.controller_ok}
              <p class="warning">
                BaseRegistrar does not authorize the controller: register() is rejected
                in the contract, for every client. Nothing can be bought until that
                changes.
              </p>
            {/if}
          {/if}
          <button
            class="primary"
            onclick={register}
            disabled={domain === 'eth' && !quote.controller_ok}
          >
            Register
          </button>
        {/if}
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
