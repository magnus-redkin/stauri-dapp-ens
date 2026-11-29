# ENS — a `.eth` name purchase in Stauri, written in Nim

Stauri keeps Chat and Wallet as its own sections; everything else arrives as a
plugin. This one owns the `.eth` purchase flow: it names the intent and shows
the state, while the account, the price confirmation, the password and both
transactions stay in the application.

```
plugin/   ens.nim — the module, with the Extism ABI shim in C
ui/       Svelte 5 bundle: name, term, price, request state
dist/     ens.wasm, ens-ui.tar.gz, ens-manifest.json
```

## The flow

1. The user enters a label and a term. `ens_quote` reads `available`,
   `rentPrice`, `controllers()` on BaseRegistrar and the registry's owner and
   resolver, and the UI shows the rent and, when it is the case, the caveat:

   > BaseRegistrar does not authorize the controller: register() is rejected in
   > the contract, for every client.

2. `ens_register_request` queues the intent. Stauri shows its own dialog with
   the account, the price and a password field.

3. On confirmation the application sends `commit`, waits the controller's
   minimum age, re-reads availability and price, and sends `register` with the
   rent as value. The commitment secret is kept in
   `<data>/ens/<chain>-<label>.json` (0600), so an interrupted purchase resumes
   without a second commit.

4. The plugin polls `ens_request_status` and shows `awaiting`, `committing`,
   `waiting`, `registering`, `done` (with the transaction) or `failed`.

The sandbox never sees an address, an amount, calldata, the password or a
transaction hash it could alter. The only permission is
`wallet:ens-register`.

## Limits

- Mainnet only: `.eth` names live on one deployment, and the addresses are
  constants (`ETHRegistrarController` v3, BaseRegistrar, ENS registry).
- `.stateofus.eth` is not here: Stauri registers it through its own screen and
  the Status registrar.
- The plugin does not open a name manager; renewals and records remain a
  separate step.

## Building

Nim 2.2, clang and lld with the `wasm32` target, pnpm.

```bash
./scripts/build.sh            # module, ui.tar.gz, manifest with hashes
./scripts/build.sh --module   # module + manifest only
```

The module is Nim compiled to freestanding `wasm32`; `plugin/pdk.h` declares the
Extism ABI by hand, `plugin/pdk.c` provides the heap and the string functions,
`plugin/jsonn.nim` scans JSON without exceptions. Same skeleton as the Notes
plugin — the language of a plugin is the author's choice.

## Installing

Open **dApps** in Stauri and paste:

```
https://github.com/magnus-redkin/stauri-dapp-ens
```
