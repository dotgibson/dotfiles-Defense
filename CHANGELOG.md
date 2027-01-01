# Changelog

All notable changes to this repo's own layer — the defensive role layer
(`detections/`, `defense/`, `docker/`, `install/`), `bootstrap.sh`, and the tooling
around the vendored `core/` subtree.

**Not** in scope: changes inside `core/`. That is a vendored copy with its own
changelog
([dotfiles-core](https://github.com/dotgibson/dotfiles-core/blob/main/CHANGELOG.md)).
A sync that bumps `core.lock` is worth a line here; the upstream contents are not.

Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

**This file starts at the point it was added, and deliberately does not backfill.**
The repo has 69 tags, and every one of them is an automatic patch bump that
`auto-tag.yml` cut in response to a `core/**` push — so the tag history records *what
was vendored when*, not a maintained release line. Reconstructing 69 headings from it
would produce 69 lines of "Core was bumped", which is both untrue as a changelog and
already recorded in `core.lock`. `dotfiles-Offense`, this repo's mirror, reached the
same conclusion: 87 tags, no version headings, and a note saying why. Real entries go
under `[Unreleased]` from here.

## [Unreleased]

### Fixed

- **`renovate.json` holds `pysigma-backend-elasticsearch` below 2.2.0, the fourth package in
  the pySigma-1 hold (#386).** 2.2.0 is the backend's pySigma-2 release (`pysigma>=2.2.0`), so
  Renovate's grouped bump to 2.3.0 contradicted the pinned `pysigma==1.5.1` and the sigma gate
  stopped at `pip install`. The pin stays at 2.1.1. `pysigma-backend-kusto` is now the only
  package without a pySigma-2 release, and the hold says so.
- **The potato runbook and the 4688 rule description now match the SID-keyed rule from #338;
  #246 stays open.** `potato_seimpersonate_4688.yml` was re-keyed from `SubjectUserName|contains:
  'APPPOOL'` onto SIDs (`S-1-5-82-`, `S-1-5-19`/`S-1-5-20`, `SubjectDomainName: 'IIS APPPOOL'`) and
  gained a true-negative fixture in #338, but `docker/validation/labruns/runbook-potato-seimpersonate.md`
  still described the old name-based rule — its prediction 2, its item-3 and bare-pool-name
  branches, its promotion table and its "Manifest consequences" section all told a host operator to
  add a `SubjectDomainName` term and a TN fixture the rule already has. Those passages are rewritten
  to the shipped rule, the promotion table gains the existing `potato_security_4688_tn.jsonl` row,
  the rule's thread-token note is reframed onto `SubjectUserSid` (and the Splunk savedsearches
  regenerated), and the `potato_security_4688.jsonl` ledger note's #338 run-on is repaired. No
  fixture is promoted — that still needs a first-party Windows capture — so #246 remains open.
- **`zircolite-constraints.txt` pins `pysigma-backend-sqlite` back to 2.0.0; the
  host-plane validation gate had been red on `main` since #354.** 2.1.0 is the backend's
  pySigma-2 release (`pysigma>=2.0.0,<3.0`), and the same file pins `pysigma==1.5.1`, so
  Renovate's minor bump turned the constraint set into a contradiction: `pip install`
  stopped at ResolutionImpossible and `sigma rules fire on synthetic event logs` failed on
  the merge commit and on every run after it, with 0 of 123 rows executed. Nothing caught
  it — `main`'s ruleset requires `sigma validate + compile` but neither validation-plane
  job, and the job is path-filtered, so the Core syncs that followed never re-ran it. With
  2.0.0 (`pysigma>=1.5.1,<2`) the set resolves and the gate
  passes 123/123 (93 with a true-negative) against zircolite v3.7.6. `renovate.json` now
  holds the backend below 2.1.0 so it moves only with the pysigma major, in the grouped
  toolchain PR; that rule is to be deleted in the same PR that takes pysigma 2. The pysigma
  2 PR itself (#353) stays open and red on purpose: sigma-cli and every pinned backend and
  pipeline still declare `pysigma<2`, and pysigma 2's `google-re2` has no Python 3.15
  wheel, so it goes green only once upstream ships.
- **Weekly detection review #351: `/identity` anchored, three token-creation rules get
  `filter_ci`, 4698 LOLBins gated, `' stop '` aligned, Harbor retitled; four proposals
  declined in the rules (#351).** The review found no coverage holes and ten scoping
  calls. Each was checked against the rule body, the gates and the fixtures before being
  adopted or declined; a decline that lives only in a closed issue gets re-proposed next
  cycle, so every decline below is recorded in the rule it concerns.
  - `linux/ssh_private_key_read`: `name|contains: '/identity'` matched every read under a
    directory whose name begins `identity` (`~/identity-service/config.yml`), a standing
    false-positive stream on a `high` rule. The SSHv1 key now has its own
    `name|endswith: '/.ssh/identity'` selection (a `contains` would still take
    `~/.ssh/identity-service/`), proven by a single-event row; the true-negative fixture
    gains both near-misses.
  - `cloudflare/cloudflare_api_token_created`, `terraform/tfc_token_backdoor`,
    `gitlab/gitlab_token_backdoor`: each shipped `condition: selection` while its folder
    siblings carried a `DEPLOY-REQUIRED` `filter_ci`, and each selects an action the IaC
    provider performs on every apply (`cloudflare_api_token`, `tfe_team_token`,
    `gitlab_personal_access_token`). Each now carries the sibling's stub on the sibling's
    actor field (GitLab, first in its folder, on the streamed event's top-level
    `author_name`, with `author_id` named as the stricter form), a `_ci_suppressed`
    manifest row proving the stub suppresses, and a deploy-time README row.
    `cloud/aws_login_profile_created` is declined in-rule: actor ≠ target is the triage
    criterion, `medium` is a triage surface, and an automation minting console passwords
    is itself worth seeing.
  - `cloud/entra_illicit_consent_grant`: the `filter_known_apps` comment and
    `falsepositives` now say that an unanchored `TargetResources|contains` allowlist hides
    a grant to a different app whenever a sanctioned id appears anywhere in the event, and
    name the two Sentinel paths to anchor on (`TargetResources[0].id` is the SP object id;
    the app id sits in `TargetId.ServicePrincipalNames`). Comment-only; nothing compiled
    changes.
  - `lateral_movement/rdp_hijack_tscon_4688`: declined, and the description now says which
    arm sees which channel. The review read the arms the other way round: the `/dest:`
    `selection` arm is deliberately not Image-pinned (the sc-create and `cmd /c` wrappers
    carry the string in their own command lines) and reads a field both channels carry, so
    the SYSTEM-via-service variant is covered on 4688 and Sysmon alike; the Sysmon-only
    `as_system` arm is the no-`/dest` interactive form, as its comment already said.
    `mstsc /shadow` is named as a different technique, out of scope.
  - `persistence/scheduled_task_suspicious_4698`: `\regsvr32.exe` and `\rundll32.exe` fired
    at `high` as bare substrings while the same rule had removed `\Users\` and `\Temp\` for
    being too common. They now require a co-occurring attacker-controlled target (URL or
    scriptlet, UNC path, user-writable directory); `mshta` stays bare. Two traps found on
    the way and written into the block: a bare `http` matches the `<Task xmlns="http://…">`
    root of every real 4698 and would have collapsed the AND (the synthetic fixtures omit
    the root, so no gate saw it — the new TN carries it), and a UNC prefix is `'\\\\'`
    because `\` is Sigma's escape. Neither LOLBin had a fixture before; three single-event
    TP rows and a dedicated TN file are added, because an aggregate TP passes when any
    event fires and would not have caught these arms going silent.
  - `lateral_movement/passthehash_4624_fanout`: `filter_machine` is a coverage decision,
    not only a noise filter — reuse of a captured machine-account hash never reaches the
    count. Stated in the base rule with why Sigma cannot narrow it (no field-to-field
    compare of `TargetUserName` against the source host).
  - `impact/service_stop_burst`: `' stop'` → `' stop '` on the net and sc arms, the anchor
    `service_stop_protected_services` already used; a bare `' stop'` also matched
    `' stopped'` and padded the distinct-CommandLine burst. Cmdlet-arm anchoring is declined
    in the rule: a piped `| Stop-Service` carries no trailing target. The precedence
    allowlist row is re-traced.
  - `impact/account_access_removal_4725`: declined in-rule. 4724 is pooled with 4725/4726
    because resetting a responder's password locks them out as surely as disabling them;
    the org-wide forced reset that trips the pool is what `filter_identity_admins` exists
    to name, and a lower-priority 4724 arm would hide the attacker who only resets.
  - `registry/harbor_image_pushed_trusted_tag`: retitled *Harbor artifact push or tag
    create (supply-chain triage surface)* to match the logic (every push and tag create
    minus the CI robot). A protected-repo selector is declined in-rule: a selection-side
    list is inert until filled, the opposite failure from a noisy filter. File name,
    manifests and htpx pairing are unchanged.
  - `google_workspace/gws_external_mail_forwarding`: verified, no change to logic. Google's
    Reports API appendix lists `email_forwarding_out_of_domain` under both `user_accounts`
    and `login`; exporter samples carry `user_accounts`, which is what is declared. Recorded
    in a logsource comment with the appendix as a reference.
  - Ledger: 124 rules, 0 added, 0 removed. `coverage-layer.json` and `COVERAGE.md` are
    unchanged (no tag or count moved); all three SIEM forms regenerate (descriptions and
    the Harbor stanza title are embedded).
  - `zircolite-constraints.txt` carries the `pysigma-backend-sqlite==2.0.0` pin as a
    stopgap: the host-plane job was red on `main` since #354 (ResolutionImpossible against
    `pysigma==1.5.1`) and could not prove the new 4698 fixtures. #360 / #361 hold the full
    fix with the Renovate cap; this is the same line so either merges cleanly over it.
- **`github_credential_backdoor` now also selects
  `personal_access_token.request_created` (#348).** This follows htpx's `gh-cred-audit`
  (htpx#139). GitHub logs the request only in orgs that require approval for
  fine-grained PATs. There it is the moment an attacker-minted token can still be denied,
  and a denied request never produces the `access_granted` the rule already selected.
  Neither PAT action had a fixture before. Each now has its own single-event TP row,
  because zircolite passes a TP file when any event in it matches, so a shared file would
  hide a typo in either action name.
- **`npm_publish_2fa_disabled` and `slack_2fa_enforcement_disabled` are retagged from
  T1685 to T1556.006 (#346).** Both fire when an MFA requirement is weakened, which is an
  authentication-process change rather than tampering with a security tool. Upstream htpx
  retagged the paired entries the same way in htpx#134, and `okta_mfa_factor_reset`
  already uses T1556.006 for this shape. The tactic stays `defense-impairment`, which
  T1556.006 carries in ATT&CK v19.2 and which matches upstream's TA0112. Detection logic
  and fixtures are unchanged.
- **`htpx.pin` moves to htpx v3.3.0, and both DPAPI rules name `dpapi-backupkey-4662`
  (#336).** Upstream retired `entries/blue/dpapi-backupkey-5145` in favour of
  `dpapi-backupkey-4662`, which keys the theft on the 4662 LSA secret read and keeps
  protected_storage 5145 as its secondary arm. The 5145 rule's `references:` URL was a
  live 404 on `/blob/main/` while the gate, still reading the old pin, stayed green. Both
  rules now reference the 4662 entry:
  - `dpapi_backupkey_5145`: the MS-BKRP hunt.
  - `dpapi_backupkey_secret_read_4662`: the theft alert.

  So `HTPX-COVERAGE.md` lists the pair under the 4662 entry. The regenerated report also
  shows upstream's npm/slack 2FA retag to `T1556.006`. The two rules here still carry
  `T1685`, and whether to follow is a separate review call.

- **Detection review 3, section C: the two findings that needed lab or estate data.**
  - **`dpapi_backupkey_secret_read_4662` keeps SYSTEM in scope, on purpose.** Running the
    extraction on the DC from a SYSTEM context (psexec to the DC, then mimikatz
    `lsadump::backupkeys` or SharpDPAPI `backupkey`) records `S-1-5-18` as the subject, so
    excluding SYSTEM would hide common post-compromise tradecraft. A new TP covers that
    read. The rule says what to do if a lab capture shows BackuprKey servicing logging as
    SYSTEM: split it into a lower-level rule, don't exclude it.
  - **The GPP User-preferences sweep threshold (10) is now DEPLOY-REQUIRED, with a README
    deploy-time row.** The count is of distinct paths, and each path carries its GPO's
    GUID, so the threshold has to clear what one user reads across all their linked GPOs.
    The TP sweep now spans four GPOs, and a new logon TN reads six files from three.

- **Detection review 3, sections A and B: defects in the review-2 rewrite, and older
  claims the rewrite carried forward.** Each fix carries a fixture that the old rule gets
  wrong.
  - **`lsass_handle_access`:**
    - The lab Sysmon config still dropped `MsMpEng.exe`/`MsSense.exe` by bare file name
      (`condition="image"`). A dumper renamed to either never reached the rule, whatever
      its filter said. The exclude now uses Defender's install directories.
    - The "PROCESS_VM_READ bit" match covered only low nibbles 0/8/A, so `0x1411` got
      through. All 128 read-capable suffixes are now listed, plus `0x40`
      (PROCESS_DUP_HANDLE).
    - The description no longer claims this is SigmaHQ's list.
  - **`registry_run_key_suspicious_target_sysmon_13`:** the generic `~1\`/`~2\` entries
    matched `PROGRA~1`/`PROGRA~2` (Program Files), which the rule deliberately leaves
    alone. They are replaced with `\PROGRA~3\`, `\APPDAT~1\` and `\LOCALS~1\`.
  - **`wmi_event_subscription_consumer`:**
    - The Destination allowlist gated only one of three arms, so an SCCM `cmd.exe /c`
      consumer could not be exempted. It now covers every arm.
    - Consumer deletions no longer alert (`Operation: Created`).
    - `pwsh` is added.
  - **`suid_bit_set`:** the `/usr/bin/yum` and `/usr/bin/dnf` entries are removed. Both
    tools run under Python, so the entries never matched. Review 2 removed the same entries
    from the cron and systemd rules and missed this file.
  - **`vault_approle_backdoor`:** secret-id lookup and destroy are routine CI
    housekeeping, and they alerted even for the allowlisted orchestrator. They are now
    excluded by exact suffix (`/secret-id/lookup`, `/secret-id-accessor/destroy`, ...).
    A `contains: '/secret-id/'` would also have hidden a mint written with a trailing
    slash (`.../secret-id/`, which Vault routes as a mint) and every role write on a
    mount named `secret-id`. Both lists are pinned to the AppRole mount
    (`auth/approle/role/`, DEPLOY-REQUIRED if yours differs). A bare suffix also exempted
    `vault auth enable -path=x/secret-id/lookup`, a `/role/` substring exempted an LDAP
    group named `role/secret-id/lookup`, and the orchestrator's mint exemption covered
    creating a role named `secret-id`.
  - **`snowflake_data_unload`:** each allowlisted stage now takes two entries, `@STAGE/`
    and `@STAGE` followed by a space (a root unload). A bare `@MY_SANCTIONED_STAGE` had
    also exempted `@MY_SANCTIONED_STAGE_EVIL`. The rule now says to write stages fully
    qualified, since an unqualified name resolves in the caller's own schema, and its
    example entries are qualified.
  - **`scheduled_task_suspicious_4698`:** it now matches every prefix of
    `-EncodedCommand` behind one or two of the switch characters PowerShell accepts (`-`,
    `/`, en dash, em dash, horizontal bar), with quotes or cmd carets allowed before and
    inside the flag (`-"e"c`, `-e^c`, `^-e`), then a space or tab, then a payload: 20
    base64 characters that may be split by quotes or carets, a quoted payload with
    spaces inside, or a variable (`%p%`, `!p!`, `$p`); behind `/` only for `/ec` and
    longer, since robocopy's `/E %OPTS%` is common. It also covers `pwsh` tasks. Quotes
    and carets are not accepted before the dash: they already count as a boundary, and
    allowing both made the pattern quadratic on a long run of quotes. Requiring the
    payload keeps `-Encoding utf8`, URLs, robocopy's `/E` and a
    script's own short `-e prod` argument out; a long base64-looking `-e` value still
    matches. Elastic needs the rewritten regex given in the rule.
  - **Splunk: two rules could never run.** When a regex sits inside an OR, the Splunk
    backend emits a search with no base (`search = | rex ...`), which Splunk rejects.
    That killed `service_creation_psexec_7045` (since #337) and the new 4698 regex.
    `gen-siem.sh` now lifts the final search's `source=... EventCode=N` into the base.
    It fails the build instead of guessing when the shape differs: anything other than
    `| rex`/`| eval` before the final search, an EventCode that is an OR operand (lifting
    it would narrow the rule), or an empty or pipe-first `search =` it does not recognise.
  - **`spoolss_pipe_impersonation_sysmon_17`:**
    - The description no longer names GodPotato, which stands up an `epmapper` pipe. The
      sibling rule already says so.
    - A TP with PrintSpoofer's real nested pipe name (`\<guid>\pipe\spoolss`) is added.
  - **`unconstrained_delegation_4624`:**
    - The description no longer claims the "machine account" variant. When that account's
      host is krbrelayx on Linux, no Windows host writes a 4624.
    - The DC filter uses exact FQDNs. `startswith: 'DC1'` exempted `DC10`.
  - **`systemd_unit_persistence`:** the documented auditd watches now include
    `/lib/systemd/system/` (split-/usr) and the global user-unit directories, each on a line
    that pastes straight into an audit rules file.

- **Detection review 2, section E: pairing and methodology bookkeeping that misstated
  coverage.** No detection logic changes.
  - **`HTPX-COVERAGE.md` under-claimed three pairs that have detections.** It listed
    `unconstrained-deleg-4624`, `cryptomine-pool-detect` and `dga-nxdomain-entropy` under
    "nothing here claims". Each detection named its pair in prose the claim regex could not
    parse: "PURPLE-TEAM … row", "companion pair", or "htpx pairs (". Each now carries the
    htpx blue-entry URL.
  - **`dns-tunnel-sysmon-22` stays unclaimed on purpose.** Its source is Sysmon DnsQuery
    alone, which the lab config does not collect, and `dns-c2.zeek` is its wire twin rather
    than an implementation of it. The script now says so.
  - **`DEFENSE-METHODOLOGY.md` table rows no longer name planes that have nothing in them.**
    - Lateral Movement claimed "Zeek SMB", but no such script exists.
    - Recon claimed Zeek, but the only Zeek Kerberos script is credential access, so it
      moved to that row.
    - The Responder and LOLBAS validation cells pointed at folds with no detection behind
      them. They now say "no detection yet".
    - Sources are corrected to the events the rules actually read.
  - **An Initial Access paragraph had drifted.** It sat after the Sysmon-13 RegistryEvent
    paragraph, so "the *registry* plane … Both rules" read as the two registry rules. It is
    back under the Initial Access paragraph it explains.
  - **The Entra count is split out.** "Six pairs of Entra/M365 identity coverage sat in
    `detections/sigma/cloud/`" now says three are Sigma rules there and three are Sentinel
    joins.

- **Detection review 2, section B: rules that could not see the attack they claim.** From the
  2026-09-28 follow-up review. Each fix was checked against the tool's own source where one
  exists, and each carries a fixture the old rule gets wrong. Host validation is 120/120
  with 92 true negatives (was 114/114 with 84); cloud stays 44/44.
  - **Kerberoasting was RC4-only.** GetUserSPNs, nxc and Rubeus do not force RC4, so an
    AES-only service account yielded a 0x11/0x12 ticket that `kerberoasting_rc4_tgs` never
    saw. New `kerberoast_spn_burst_4769` counts distinct user SPNs per source address, 5 in
    10 minutes, in any encryption type. The RC4 rule stays as the single-event fast path,
    and its description no longer says the tools force RC4.
  - **DPAPI backup-key theft was watched on the wrong channel.** SharpDPAPI `backupkey`,
    `dpapi.py backupkeys` and mimikatz read the `G$BCKUPKEY_*` LSA secret over LSARPC
    (verified in SharpDPAPI `lib/Backup.cs`). New `dpapi_backupkey_secret_read_4662` covers
    the DC-side 4662 SecretObject read (T1003.004). `dpapi_backupkey_5145` is demoted to a
    low-severity MS-BKRP hunt and says what `protected_storage` actually carries.
  - **`scheduled_task_suspicious_4698` missed impacket atexec.** atexec's
    `cmd.exe /C … > %windir%\Temp\<x>.tmp 2>&1` is now matched (checked against
    `atexec.py`), along with PowerShell's `-e`/`-ec`/`-w 1`/`-win h` and a path-less `mshta`.
    The atsvc pipe rule's claim that the 4698 rule catches atexec is now true, and it notes
    the `-silentcommand` exception.
  - **Allowlists keyed on a name the attacker can take:**
    - `spoolss_pipe_impersonation_sysmon_17` now requires the exact
      `C:\Windows\System32\spoolsv.exe`; PrintSpoofer renamed to `spoolsv.exe` had been
      filtered.
    - `cron_persistence`, `systemd_unit_persistence` and `ssh_authorized_keys_write` now use
      exact `exe` paths instead of basename `endswith` (`/tmp/dpkg`).
    - Their dnf, yum, cloud-init, ansible, salt, puppet and chef entries are removed. Those
      tools run under a Python or Ruby interpreter, so auditd records the interpreter as
      `exe` and the entries never matched. The same applies in `suid_bit_set`.
  - **`lsass_handle_access`** now matches on the PROCESS_VM_READ bit (SigmaHQ's suffix list)
    instead of five exact masks. `0x1f0fff` and `0x410` got through before.
  - **`k8s_pod_exec_attach`**:
    - It matched `create` only. WebSocket exec from kubectl 1.30+ is audited as `get`, so
      both verbs are now matched. This is an assumption to confirm against a real apiserver.
    - It dropped every service account, including a token stolen from a pod. It now
      allowlists named controllers only.
  - **`vault_approle_backdoor`**:
    - It covered only `role/` paths. It now also covers `users/`, `groups/`, `certs/` and
      `map/`: `vault write auth/userpass/users/backdoor policies=root` did not fire, and the
      description's cert claim did not match.
    - It fired on every CI secret-id mint. Those are now exempt only for allowlisted
      orchestrator entities.
  - **`rdp_hijack_tscon_4688`** now also fires on `tscon <id>` run as SYSTEM with no `/dest`,
    the classic hijack. That arm is Sysmon-only, and the rule says what a 4688 deployment
    substitutes.
  - **`wmi_event_subscription_consumer`** alerted on a Command Line consumer only when it named
    an interpreter. A consumer pointing at a dropped binary now alerts, less a Destination
    allowlist.
  - **`registry_run_key_suspicious_target_sysmon_13`** now also matches `%APPDATA%`-style
    unexpanded values and 8.3 short names.
  - **New `service_binary_windows_root_7045`** (medium) covers a service binary directly in
    `%SystemRoot%`. It catches `psexec -r <name>` and impacket `-service-name`, which beat the
    PsExec rule's name-keyed branches. It is a separate rule with a vendor allowlist, not a
    branch of the high PsExec rule, because the PsExec rule's own TN is a vendor binary in
    exactly that place.
  - **`gpp_cpassword_sysvol_5145`**:
    - Users read their GPOs' `User\Preferences` at every logon, so a single read of those was
      noise. The single-event alert is now scoped to `Machine\Preferences`.
    - User preference files move to a new per-user distinct-file fan-out correlation
      (10 in 10 minutes).
    - `Drives.xml`, one of the six cpassword-bearing files, is added.
  - `detections/README.md`: the rule, deploy-time and backend-work rows are updated, and the
    header count is now 124 rules / 148 documents.

- **Detection review, section C (8-13): six rules that missed the attacker's variant, one
  mislabelled technique, and a new Kerberos enumeration rule.** Each fix carries a fixture
  that the old rule gets wrong. Host validation is 114/114 with 83 true negatives (was 80);
  cloud validation stays 44/44 with more lines per fixture.
  - **`wmiexec_wmiprvse_child_4688`:** it required the `ADMIN$` share, but impacket takes
    the share from `-share`, so `-share C$` evaded it. NetExec, which the rule names, never
    used the loopback share at all: it redirects to `\Windows\Temp\<6>` or, fileless, to
    `\\<attacker-ip>\<share>\`. The rule now matches the redirect shape both tools build
    (`/Q`, `/c`, ` 1> `, `2>&1`) wherever it points, and gains its first TN (a WmiPrvSE-run
    script with no redirect). `-nooutput` leaves no redirect and is recorded as a gap,
    because a bare `WmiPrvSE → cmd /Q /c` is too generic to alert on.
  - **`passthehash_4624_fanout`:** machine accounts (`$`) and `ANONYMOUS LOGON` fan out
    across hosts as routine traffic and could trip the correlation on their own. The base
    now drops both; Kerberos stays in scope. A new TN of six `WS07$` logons fires the old
    rule and not the new one.
  - **`asrep_roast_probing_4771` is a Kerberos password spray, not AS-REP roasting.** 4771
    `0x18` is a bad password at pre-authentication. It is retagged `T1110.003`
    (credential-access) and retitled; filename and ids are kept. T1558.004 stays covered
    by `asrep_roast_4768`.
  - **New `kerberos_user_enum_4768`** takes over the enumeration claim the 4771 rule used to
    make: 4768 status `0x6` (unknown principal), distinct names per `IpAddress`, 10 in 10
    minutes (`kerbrute userenum`, GetNPUsers with a user list). Tagged T1087.002
    (discovery), with TP, TN and outside-window fixtures.
  - **`k8s_clusteradmin_binding`:** a binding's `roleRef` is immutable, so the realistic
    escalation is a `patch`/`update` adding a subject to the existing `cluster-admin`
    binding, and that patch carries no `roleRef`. A new arm matches it.
  - **`k8s_privileged_pod_created`:** a privileged `initContainer`, or a privileged
    ephemeral container attached through the `ephemeralcontainers` subresource, got past
    it. It now has arms for both, and the array-traversal DEPLOY-REQUIRED note names the
    new arrays.
  - **`vault_bulk_secret_read`:** it grouped by `auth.entity_id`, which Vault omits for
    root and orphan tokens, so a leaked root token's sweep was never counted. It now groups
    by `auth.accessor`, while the allowlist stays on the stable entity id. The `secret/`
    prefix is only the dev-server default, so it is now a DEPLOY-REQUIRED list of KV mounts.
    The group-by change is proven by the compiled Splunk form (`by auth.accessor`). The
    cloud plane cannot run correlations.
  - **`snowflake_data_unload`:** the internal-stage filter was `contains '@~'/'@%'`, so a
    stage reference in a SQL comment (`COPY INTO 's3://…' … /* @~ */`) suppressed an
    external unload. It is now anchored with `startswith 'COPY INTO @~'/'COPY INTO @%'`,
    which fails toward alerting. A regex was avoided because the cloud evaluator does not
    run `|re` and Elastic would need a rewrite. `COPY INTO @~` followed by `GET` is noted
    in the rule as a future correlation. The DEPLOY-REQUIRED `filter_known_stages` had the
    same `contains` bypass (`/* MY_SANCTIONED_STAGE */`) and is anchored the same way.
  - `detections/README.md`: rows updated, and the stale `sigma/` header count is corrected to
    121 rules / 142 documents.

- **Detection review, section C (1-7): seven rules with a dead term, an easy evasion, or an
  allowlist keyed on a name the attacker picks.** Each fix carries a fixture that the old
  rule gets wrong: it misses the new TP or fires on the new TN. Host validation is 111/111
  with 80 true negatives (was 77).
  - **`potato_seimpersonate_4688`:** 4688 renders NETWORK SERVICE as the computer account
    and an app pool as its bare pool name, so the `NETWORK SERVICE` term never matched and
    `APPPOOL` caught only pools with the word in their name. It now keys on SIDs
    (`S-1-5-82-*`, `S-1-5-19`, `S-1-5-20`) with name fallbacks. The fixture's
    `IIS APPPOOL\DefaultAppPool` SubjectUserName was not what Windows writes; it is now
    corrected, and a SYSTEM TN was added.
  - **`recovery_inhibition_process` (`test`):** it adds `vssadmin resize shadowstorage`,
    PowerShell `Win32_ShadowCopy` removal, and `wbadmin delete systemstatebackup/backup`,
    and `recoveryenabled` no longer requires the literal `no`. The old rule caught 1 of the
    6 forms; the new rule catches all 6, and read-only near-misses stay silent.
  - **`suid_bit_set`:** `/usr/bin/install` (`install -m 4755 /bin/bash /tmp/.x`) was
    allowlisted, and every entry was a basename suffix, so `/tmp/dpkg` passed too. The
    allowlist is now full paths.
  - **`shadow_file_read`, `ssh_private_key_read`:** the allowlists keyed on `comm`, which a
    renamed copy or `prctl` sets. They now key on full `exe` paths, and cron is added to
    the shadow allowlist. The SSH rule no longer fires on `*.pub`.
  - **`lsass_handle_access`, `mass_file_read_4663`:** a dumper or collector renamed to
    `MsMpEng.exe` / `SearchIndexer.exe` anywhere on disk was filtered. They now use full
    paths, with Defender matched by its protected Platform directory.
  - **`data_destruction_wipe`:** diskpart never carries `clean` on its own command line.
    The branch now matches the shell that pipes it in; `diskpart /s` is deliberately left
    unmatched.
  - **`archive_staging_utility`:** it fired at high on extraction (`7z x -p…`, `rar x -p-`,
    `tar -xf … -C %TEMP%`). It now requires a create verb per archiver. Sigma's
    case-insensitive `' -c'` also matched tar's `-C <dir>`, so tar uses its named create
    clusters. The Splunk precedence sign-off was re-traced for the new condition.

- **Detection review, section B: two unread telemetry planes, an AD CS row that over-claimed,
  and a PsExec rule that missed both PsExecs.**
  - **Sysmon registry events had no reader.** The lab config collects Run keys and WDigest
    `UseLogonCredential` (Sysmon 12/13), and the methodology lists Sysmon 13 as a source,
    but no rule read either, and T1547.001 / T1112 were in neither the coverage nor the
    `known-absent` ledger. New: `wdigest_uselogoncredential_enabled_sysmon_13` (value set
    to 1, no filter) and `registry_run_key_suspicious_target_sysmon_13` (a Run/RunOnce value
    launching from a user-writable path or through a script host, with a DEPLOY-REQUIRED
    per-user-app allowlist). Its Splunk form is recorded in the precedence allowlist.
  - **New `dcsync_non_dc_machine_account_4662`** covers DCSync by a machine account that is
    not a DC. `dcsync_replication_4662` drops every `$` subject by design, so this is the
    replication-rights ACL backdoor on a computer object, or a MachineAccountQuota account
    used for DCSync. `experimental`, with a DEPLOY-REQUIRED DC list. It does **not** see
    DCSync as a real DC's account from an attacker host (the ESC8 tail): 4662 carries no
    source address. That is now recorded as an open gap in `DEFENSE-METHODOLOGY.md`
    rather than implied as covered.
  - **The AD CS methodology row** claimed a "4886 SAN" check on the `siem` plane. Nothing
    performs one: `adcs_esc1_san_mismatch_4886` surfaces every request for analyst triage,
    and its description now says the filename names that question, not a comparison it
    makes. The row now reads what exists (`sigma, siem`: 5145 pipes, 4886/4887 requests
    with SAN compared at triage, 4624 relay mismatch).
  - **`service_creation_psexec_7045` described impacket-psexec and PsExec but matched only
    smbexec.** It now adds Sysinternals `PSEXESVC` and impacket-psexec's
    `%systemroot%\<8 letters>.exe` behind a 4-letter service name (shapes taken from
    impacket's `serviceinstall.py`). Its fixture had paired `PSEXESVC` with a `%COMSPEC%`
    path, which no real PsExec does; it now carries one event per shape plus a near-miss
    TN. The old rule fires on one of the three. This is the corpus's first `|re` rule;
    Lucene cannot take the anchored, `(?i)` pattern, so the Elastic form carries a
    DEPLOY-REQUIRED rewrite and a README backend-work row.

- **Detection review, section A: thirteen rules that could not fire (wholly or in one arm),
  or whose allowlist could never suppress, because rule and fixture shared a guess about
  the vendor's log.** Every
  corrected name below was checked against a primary source (vendor docs or source code),
  and each fixture was rebuilt in that shape. Run against the new fixtures, the old rules
  fail ten validation cases; the new ones pass 44/44 cloud and 108/108 host.
  - **GitHub:** `github_self_hosted_runner_registered` keyed on `self_hosted_runner.created`,
    which GitHub does not emit; it now matches `*.register_self_hosted_runner` and
    `*.configure_self_hosted_jit_runner`. `github_credential_backdoor`'s deploy-key arm used
    `repo.create_deploy_key`; GitHub logs a deploy key as `public_key.create` (github/docs
    audit-log data).
  - **Slack:** `slack_external_shared_channel` keyed on two action names Slack does not have;
    it now uses `external_shared_channel_invite_created` / `_accepted` / `_approved` /
    `external_shared_channel_connected`.
  - **Harbor:** a push is audited as `operation: create` (there is no `push` operation), and
    the actor is `username`, not `operator`. So `harbor_image_pushed_trusted_tag` never fired,
    and none of the three Harbor allowlists suppressed anything. The trusted-tag rule now
    also catches a tag re-pointed at an existing digest (`create` on `tag`).
  - **PyPI:** the collaborator rule missed the `invite` / `accepted` path (the takeover
    path) and now names project-creation's `add Owner` as a false positive. The token-upload
    rule's filter keyed on a `publisher_type` column that does not exist; it now reads
    `project:release:add` with `additional.uploaded_via_trusted_publisher`, so a
    trusted-publisher upload is finally suppressed. The trusted-publisher rule looked for a
    journal entry Warehouse never writes; it now keys on the `project:oidc:publisher-added`
    event.
  - **Google Workspace:** `gws_admin_role_grant` missed `GRANT_ADMIN_PRIVILEGE`, the actual
    super-admin grant, and mislabelled `GRANT_DELEGATED_ADMIN_PRIVILEGES` as one.
  - **GCP:** `gcp_iam_policy_backdoor` required a leading-dot, exact-case `.SetIamPolicy`,
    missing Resource Manager's `…projects.setIamPolicy`, bucket `storage.setIamPermissions`
    and the `SetIAMPolicy` spelling. Each casing is now listed.
  - **AD:** `ldap_recon_property_reads_4662` used legacyExchangeDN's GUID for
    servicePrincipalName (now `f3a64788-…`, MS-ADA3), so its Kerberoast half never fired.
    `ldap_recon_search_filter_1644` matched the bitwise-OID form a DC never logs (1644
    rewrites it to `userAccountControl&<bits>`) and `trustedForDelegation`, which is a
    PowerShell pseudo-property rather than an LDAP attribute.
  - **Jenkins:** the Audit Trail plugin's default pattern logs neither `/script` nor
    `generateNewToken`. Both rules now carry a `DEPLOY-REQUIRED` note and a README
    deploy-time row, and `jenkins_script_console` drops to `experimental`.
    `npm_publish_2fa_disabled` (#149) and `snowflake_network_policy_change` also drop to
    `experimental` while their fields are unconfirmed. 17 fixtures move to
    `vendor-documented`, each citing its source.

- **The host validation gate now tests correlation `timespan`, and runs the current SQL
  backend.** #333 pinned `pysigma-backend-sqlite` to 1.2.4 because 2.0.0 windows each
  correlation on the event time and the fixtures had none. The 34 correlation fixtures now
  carry `Event.System.TimeCreated` (one second apart, inside the shortest 5m window), and
  each of the 16 correlation rules gains an `-outside-window` case: the same TP events
  re-timed so no window holds the threshold (a burst that is simply too slow). Those 16
  cases fail on 1.2.4, which ignores the window, and pass on 2.0.0, so the pin moves to
  `==2.0.0` rather than floating: the backend version decides whether half of every
  correlation rule is tested. 108/108 on a fresh install.

- **The host validation plane went red overnight with nothing in the repo changed: every
  correlation rule stopped firing.** zircolite 3.7.6 floats `pysigma-backend-sqlite>=0.1.1`,
  and 2.0.0 (2026-09-26) started enforcing correlation `timespan` on a `timestamp` column
  that the synthetic fixtures do not carry, where 1.2.x compiled a bare `GROUP BY`/`HAVING`
  and ignored the window. All 20 `value_count`/`event_count` cases went silent (72/92),
  bisected to that one package. zircolite 4.1.0, which requires sqlite >=2.0.0, fails the
  same 20, so the fix is a pin, not an engine bump: `zircolite-constraints.txt` now holds
  `pysigma-backend-sqlite==1.2.4` (92/92), reversing its old "backends stay zircolite's
  business" line with the reason. Lifting the pin means timestamp-aware fixtures, so the
  gate exercises the windows it currently never tested.

- **Weekly detection review (#324): one rule contradicted its own description, five
  scoping fixes, two status corrections.** The review found no coverage holes and no
  unpaired red attacks. Each change below that has a new near-miss fixture was checked
  against the pre-change rule first, so the fixtures are regression tests, not assertions.
  - **`ccache_theft_staging` claimed tool-name independence it did not have.** Its
    description said it keyed on the handling process "not a tool name", but the condition
    ANDed an `Image|endswith` list of 25 tools. A copied or renamed `cp`, or any static
    exfil binary not on the list, walked past it. The ccache path in argv is now the whole
    signal. The only exclusion is `filter_krb5_clients`, the six krb5 utilities that name a
    ccache legitimately with `-c`. The description no longer says those never do. The
    trade is stated in the rule: a binary renamed to `klist` evades an Image filter, which
    is one attacker-chosen name out of six where the old gate let through every name not
    among 25. The renamed-binary TP did not fire on the old rule.
  - **`jenkins_script_console` paged on `/scriptApproval`.** `uri|contains: '/script'` also
    matched the In-Process Script Approval page, which is routine admin activity, and it
    fired at `high`. That page is now excluded with `filter_script_approval`, not by
    anchoring with `endswith`: nothing pins whether `uri` holds a parsed path or the
    Audit Trail line it came from, and an anchored match silently dies on the second shape.
    The redundant `/scriptText` entry is gone, since `/script` is its prefix.
  - **`service_stop_burst` had nowhere to put the allowlist its prose asked for.** The
    base event gains `filter_maintenance_parent` (DEPLOY-REQUIRED), with a comment saying
    never to list a deployment agent (ccmexec, PSEXESVC, gpscript, RMM) or a host, because
    that is how the real teardown gets pushed. Its TN is six distinct stops from the
    allowlisted parent, past the `gte: 5` threshold. The generated Splunk search mixes
    `OR` and `NOT` the same way the BitLocker rule's does, and is recorded in the
    precedence allowlist with the same reading.
  - **`ntds_dump_ntdsutil_vss_4688`**: `selection_shadow` put the binary name inside its
    CommandLine tokens (`'vssadmin create shadow'`), so
    `C:\Windows\System32\vssadmin.exe create shadow` did not match. It now uses the verbs
    alone, with a new regression fixture. The bare-Image `selection_diskshadow` branch is
    kept on purpose and now says why: diskshadow runs from a `.dsh` script, so a verb gate
    would miss the real attack.
  - **`wmi_event_subscription_consumer`**: the bare `-enc` keyword also matched
    `-encoding`. It is now anchored as `'-enc '`, `'-ec '` and `-EncodedCommand`.
  - **`entra_sp_credential_backdoor`** gains `filter_app_automation` (DEPLOY-REQUIRED),
    keyed on the rotation principal's **object id** via `InitiatedBy|contains`. That is the
    `entra_directory_role_grant` shape, for the same reasons. Its own top false positive is
    CI/CD secret rotation, and it was the one credential-backdoor rule with neither a
    filter nor a reason for lacking one. The hand-written Sentinel form is unchanged,
    matching its `entra_illicit_consent_grant` sibling, which also leaves the allowlist
    to the Sigma rule.
  - **`asrep_roast_4768` and `kerberoasting_rc4_tgs` are now `status: test`.** Both are
    invariant tripwires with committed TP and TN fixtures and no placeholder, which is
    what `test` means here.

- **`detections/README.md`'s tables had drifted from the corpus (#314).** Adds the ten
  missing substitution rows — `aws_snapshot_share_external`, `azure_vm_run_command`,
  `azure_keyvault_bulk_secret_read`, both remaining `gcp_*` rules,
  `host_enum_srvsvc_wkssvc_5145`, `local_group_enum_sweep_4798_4799`,
  `gws_illicit_oauth_grant`, `k8s_pod_exec_attach`, `harbor_image_pushed_trusted_tag` —
  and the three missing rule-table rows: `gcp_iam_policy_backdoor`,
  `gcp_audit_log_sink_deleted`, `asrep_roast_4768`. The last of those is easy to miss
  because a differently-named sibling is listed (`asrep_roast_probing_4771`, the
  correlation); they are separate rules.
  **Two of the twelve markers were not substitutions at all**, which is why they had no
  home and is recorded as its own finding rather than papered over.
  `k8s_privileged_pod_created`'s marker is about how your backend expands JSON arrays;
  `slack_2fa_enforcement_disabled`'s is about writing a collector mapping so the rule can
  tell an enable from a disable. Neither has a placeholder to replace, so neither fits a
  table headed *Substitutions* with `Substitute` / `Until you do` columns. They get a
  second table — **Deploy-time backend work** — rather than a marker of their own, because
  `deploy-required.sh` is the one checklist an operator runs before deploying and both
  belong on it: skip either and the rule ships subtly wrong rather than merely noisy, which
  is the harder failure to notice.

- **`service_stop_protected_services` matched its keywords anywhere on the command line,
  and `Set-Service` did not require the disable (#307).** Two matching defects underneath
  the `level: high` the #302 review raised; the level itself is defensible and is unchanged.
  `protected_services` is ANDed with a stop/disable verb but matched against the WHOLE line,
  so the short keywords collided with path and flag arguments:
  `sc stop Spooler >> C:\Backup\logs\svc.txt` is a Spooler stop that paged as a backup-agent
  teardown, and the analyst could not tell from the alert why it fired. That is the kind of
  false positive that erodes trust faster than volume does — and the rule's own advice to
  *extend* the list made it worse rather than better, which is why the advice now says how.
  Keywords are now split by whether they can collide. A distinctive product or service name
  goes in bare (`veeam`, `msexchange`, `backupexec`, `windefend`, `mssql`, `sqlserveragent`,
  `swprv`, …); a short or generic token is guarded by the character that precedes a service
  name — a space or an opening quote, where a path component is preceded by a backslash
  (`' backup'` / `'"backup'`, `' vss'`, `' sql'`, `' sentinel'`, `' defend'`, `' sense'`).
  The guard idiom is the one `service_stop_burst` already uses for taskkill's `'/f '`.
  `Set-Service` moves into its own selection requiring `Disabled` alongside it, because
  `Set-Service` is equally how you start a service, rename it, or edit its description —
  `Set-Service -Name MSSQLSERVER -Description "nightly maintenance window"` used to page at
  `high` for a text edit. Matched on `Disabled` rather than `-StartupType Disabled` so the
  colon form and PowerShell's parameter abbreviations still match. This makes the arm
  consistent with its own net/sc sibling, which already insists on `start= disabled` rather
  than firing on any `sc config`.
  The rule gains its first true-negative fixture, carrying one line per defect — and both
  lines were checked against the pre-change rule and **did** fire there, so it is a
  regression test rather than an assertion. Eighteen realistic teardown forms were checked
  the other way for lost coverage: none, and `sc stop swprv` and `sc stop Sense` are newly
  caught, because naming the real service short names covers cases the generic tokens missed.
  No `filter_*` block: the defect is positional, and a filter can only exclude named benign
  shapes, not express "the keyword is in the service-name slot". It also keeps a `NOT` away
  from the rule's existing top-level `OR`, so the Splunk precedence allowlist is untouched.
  The third item this issue was filed with — that `' stop '` needs surrounding spaces and so
  misses `sc stop svc` — was retracted on the issue before any work started, and is correct
  as written.

- **`vault_secret_read` had no allowlist, while its own prose told you to use one (#306).**
  The correlation's description said "batch jobs that read many secrets should be
  allowlisted" and its `falsepositives` said "allowlist the entity" — and there was no
  `filter_*` block on either document to allowlist it in. Both cloud twins ship that list on
  the base rule for exactly this reason (`aws_s3_bulk_exfil` → `filter_bulk_readers`,
  `azure_keyvault_bulk_secret_read` → `filter_secret_automation`), and the Azure rule names
  Vault as its model twice while offering the remedy Vault could not. A deploy identity
  hydrating config reads 20+ distinct `secret/` paths in ten minutes and clears the
  `gte: 20` threshold on its own, so the rule fired on routine automation with nowhere to
  send it — the S3 rule's stated failure mode, where someone mutes it and the mute is the
  blind spot.
  Adds `filter_secret_automation` to the **base** document, keyed on `auth.entity_id`: the
  field the correlation already groups by, so allowlist and aggregation agree by
  construction, and the only stable Vault identity — the entity id survives token renewal,
  re-auth and rename, where `auth.display_name` is a mutable label and `auth.accessor`
  changes with every token. The filter sits on the base event rather than the threshold
  because raising the threshold to clear your largest batch job blunts the rule for every
  other identity. Both fixtures gain the field so the exclusion is actually proven: the TN's
  first line is a `secret/` read by the allowlisted entity, and swapping that id back to the
  TP's makes the line fire, so the filter is demonstrably the only thing silencing it.

- **`entra_directory_role_grant` allowlisted a display name (#306).** `filter_iga` keyed on
  `Identity`, the AuditLogs actor display-name column — mutable and non-unique, so the
  allowlist stops matching the day IGA renames the service principal. It fails *open* here,
  which means noise rather than a miss, and that is the direction that ends in a mute. Its
  two Azure siblings go out of their way to warn against precisely this
  (`azure_keyvault_bulk_secret_read`: "The value is an object id (oid), **NOT a name**";
  `azure_vm_run_command`: a name-shaped entry for a service principal "matches nothing and
  leaves the rule as noisy as an empty allowlist, **while looking filled in**"); this was
  the one rule in the set that had not had that treatment.
  Now matches the actor object id with `InitiatedBy|contains`. The path is not the same for
  every actor — `InitiatedBy.user.id` for a human, `InitiatedBy.app.servicePrincipalId` for
  an app, never both, which is why this repo's own hand-written Sentinel queries coalesce
  the two arms. Sigma cannot coalesce, so a single dotted key would silently cover only one
  kind of actor, and automation — the case the filter exists for — is the kind it would
  miss. Matching the column covers both, and keeps the field flat, which is what lets the
  rule stay in the EVTX validation plane instead of being rewritten into the cloud one. The
  comment now also warns against `InitiatedBy.app.appId`: that is the *application*, so
  allowlisting it exempts every principal using it. The fixtures carry one arm each — user
  on the TP, app on the TN — and the TN's `appId` is deliberately a different guid from its
  `servicePrincipalId` so the pair shows the two are not interchangeable.
  Finding 3 of #302 (`okta_mfa_factor_reset` missing a `filter_helpdesk` scaffold) stays
  declined: every Okta sibling is filter-free, as is the cross-platform twin
  `gws_admin_role_grant`, so the absence is the SaaS-audit convention rather than an outlier.
- **`DEFENSE-METHODOLOGY.md` claimed GCP had reached its resource plane. It had not
  (#305).** The plane-axis passage read "AWS and GCP both reached their resource planes" —
  written while the Azure gap was being closed, with GCP asserted rather than checked. The
  error was load-bearing rather than cosmetic: a ledger saying a plane is covered is a
  reason for the weekly `/coverage-gap` sweep not to look there, so the false sentence hid
  the gap it described, which is why correcting it is listed as the prerequisite on the
  issue and would have been worth doing even with no rule attached. `CHANGELOG.md`'s own
  #280 entry carries the same claim; that entry is left as the historical record it is, and
  this line is the correction.
  **T1530 on GCS is declined in the same pass**, with its reopen condition:
  `storage.objects.get` is Data Access telemetry, off by default, so a GCS twin of
  `aws_s3_bulk_exfil` would be inert on most estates — the argument already used to decline
  T1526/T1580/T1069.003. It carries **no `known-absent` marker id**, and both the
  methodology and `detections/README.md` now say why: the marker gate reads the corpus, not
  the corpus per provider, and `aws_s3_bulk_exfil` already covers T1530, so listing the id
  would fail the build in the other direction. A decline scoped to a provider rather than a
  technique can only live in prose.

- **htpx pin bumped to `7f369ee37ee5` (3.2.0+3), the first pin on an untagged commit
  (#297).** Upstream's four new entries are two GCP pairs — `gcp-gce-startup-script-exec`
  ↔ `gcp-gce-metadata-audit` (T1651, Compute Admin Activity) and `gcp-gcs-mass-exfil` ↔
  `gcp-gcs-exfil-audit` (T1530, GCS Data Access) — and no release tag has reached them, so
  `version`/`tag` now record `3.2.0+3` and say "none" in words rather than naming a ref
  that does not exist. The pin file documents that shape for the next time. Nothing was
  renamed or retired upstream, so every claim still resolves and the gate was green either
  side: 103 reference URLs, 99 blue entries named, back-refs intact. The report diff is the
  whole content of the bump — 105 blue entries to 107, with the 99 claimed here unchanged
  and both new entries landing in "htpx blue entries nothing here claims". That GCP
  resource-plane gap is recorded, not accepted by default: filed separately so this bump's
  diff stays the pin and the generated report, the same split #277/#280 used for Azure.

- **`systemd_unit_persistence` allowlisted the binary an attacker writes units with
  (#302).** `filter_provisioning` carried `/systemd` and `/systemctl` by `exe|endswith`
  under a comment claiming it was the "same list as cron_persistence, same reason" — and
  cron's list has neither. The claim was false and the two entries were an evasion:
  `systemctl edit --force --full evil.service` and `systemctl link /tmp/evil.service`
  both attribute the unit-file write to `/systemctl`, so the rule was silent on two
  first-class variants of the T1543.002 it exists to catch. Neither entry was justified
  anywhere — #210 folded them into the package-manager list without a measured reason.
  Dropping them outright would have reintroduced the `systemctl enable` symlink noise
  they were presumably there for, so the suppression is now **scoped by path instead of
  by binary**: `filter_systemctl_wants` matches only the `<target>.wants/` symlink farm
  that carries the volume, and `filter_systemd_runtime` only PID 1 writing under `/run`.
  A unit written at the top level of a watched directory alerts again, whoever wrote it.
  `filter_provisioning` is now cron's eleven entries exactly, so the comment is true.
  Proved rather than asserted: the two new manifest rows
  (`linux-systemd-persist-systemctl-edit`, `linux-systemd-persist-runtime-generated`)
  **fail on the pre-change rule** and pass on this one, and each carries the near-miss
  true negative showing the narrowed suppression still suppresses. The transient-unit
  path (`systemd-run`, `StartTransientUnit`) is written by PID 1 under `/run` and is
  therefore still suppressed — recorded in the rule as the accepted cost of not muting
  it on every reboot's generator output.

- **`core-verify` asks the integrity question again, and `core-check` gets the freshness
  one back (dotgibson/dotfiles-core#691).** Adopting the fleet vocabulary pointed the
  canonical `core-verify` at this repo's upstream-tag query and demoted `core-check` to an
  alias of it. Those are two different questions: freshness is *is there a NEWER Core
  upstream?*, integrity is *is THIS `core/` the tree `core.lock` pins?* — and Core's
  `scripts/make-vocabulary.txt` defines the canonical verb as the second. So the register
  read green on a target answering something else, while this repo still had **no local
  integrity check at all**: `core-integrity.yml` ran one in CI and nothing ran one here.
  `core-check` is a real target again, with help text naming its question, and
  `core-verify` delegates to Core's own `scripts/core-integrity.sh` from a `CORE_REPO`
  checkout — the same invocation CI uses, and the only implementation that knows how the
  fan-out filters the vendored subtree. It probes with `-f` plus `bash …` rather than
  `-x`, so a checkout that lost the exec bit does not fail it spuriously. Verified both
  ways against a sibling clone at core v6.1.0: `core-verify` reports `pristine`,
  `core-check` reports `current`.

- **The SUID tripwire tested the wrong argument for the one chmod that matters, and the history
  rule watched a syscall that could never be recorded.** Both are documented auditd rules rather
  than Sigma logic, which is why neither fixture nor gate could see them. `suid_bit_set` shipped
  `-S chmod,fchmod,fchmodat -F a1&04000`, but the mode is `a1` only for `chmod(path, mode)` and
  `fchmod(fd, mode)`; `fchmodat(dirfd, path, mode, flags)` carries it in `a2`, so for every
  `fchmodat` the kernel ANDed a **pathname pointer** against 04000 and recorded or dropped the
  event depending on where the string happened to sit in memory. That is not a corner case:
  `fchmodat` is what coreutils and glibc's `-at` paths call, and it is the only path-based chmod
  that exists on **arm64**, which has no `chmod` syscall at all — so on an arm64 host the whole
  rule rested on the broken predicate. Now split by argument position, four lines instead of two,
  with the arm64 load failure and `fchmodat2` both written down. `history_clearing` had the twin
  defect one layer along: it listed `ftruncate`, which takes a descriptor and emits no PATH
  record, so under `-F dir=` it was never recorded — dead in the list rather than merely noisy —
  while `: > ~/.bash_history`, the canonical clear, is an `open` with `O_TRUNC` and was not in the
  list at all. Replaced with `open`/`openat` O_TRUNC lines (flags in `a1` and `a2` respectively,
  the same split), and coreutils `truncate -s0` is now named as genuinely unreached from the file
  plane rather than silently missed. Neither rule's Sigma changed; both descriptions now predict
  what a lab run must show, including the `truncate -s0` non-result.

- **Three auditd rules assumed an ingestion model nothing stated.** `ssh_authorized_keys_write`,
  `ssh_private_key_read` and `history_clearing` match `key` (SYSCALL record) and `name` (PATH
  record) in one selection, which only works where the pipeline coalesces the records of one
  auditd event into a single document — auditbeat/Elastic and the Splunk auditd TA do, a raw
  line parser does not, and there the three are inert while the key-only rules beside them keep
  working. Stated in each rule and in `detections/README.md`, alongside a note that syscall
  argument positions are per syscall rather than per family.

- **The potato rules cited the pre-re-measurement figures, and one of them argued the opposite of
  the record it cites.** `2026-08-token-mismatch-sysmon-1.md` was re-measured over the full corpus
  on 2026-08-30 — 147 Sysmon-1 records became **1491**, and four recognised potato captures became
  **six** — but the rules reading it were not updated with it. Seven hand-written locations still
  said 147 / four captures / 4-of-4, across `token_theft_parent_child_mismatch_sysmon_1.yml`,
  `potato_seimpersonate_sysmon_1.yml`, `DEFENSE-METHODOLOGY.md`, `fixture-provenance.tsv` and
  `docker/LAB-VALIDATION-PLAN.md`. Corrected to 5 of 6 over 1491, with the sixth (PrintSpoofer)
  named and explained rather than absorbed into a count: its operator was already an interactive
  admin, so no service identity appears on that event and neither rule can reach it. The count of
  payloads the pair's `Image` list drops was also stale at two — it is three (`notepad.exe`,
  `whoami.exe`, `nc64.exe`), which is a third of the rule's own detections rather than a quarter.
  The `ParentUser`-availability note in both rules said "only the one from a 2022 host carries
  ParentUser"; four of the 1491 do, two of them the `-` placeholder.
  The one that mattered beyond bookkeeping is the rejected negated-filter variant. The rule
  defended rejecting it on the premise that it "finds the same 4 of 4 on this corpus and nothing
  more, so it buys no coverage here" — i.e. rejected *despite* being equivalent, purely on the
  Splunk `NOT`-on-missing-field conversion hazard. The record says the opposite: over 1491 records
  it matches **8**, not 5, and two of the three extra are arguably wanted, so the decisive
  objection is the third — a `ParentUser` of `-`, which does not contain SYSTEM and so passes a
  negated filter, in a corpus where 401 of 1491 records resolve no parent at all. The rule now
  makes both arguments instead of the weaker one. No detection logic changed; the Splunk deploy
  form is regenerated.

- **The potato runbook now says what it predicts, and four things in it were wrong.** #246 is
  host-bound and stays open — every one of its three items needs a Windows host running a real
  potato, and no second public corpus fills the gap (`OTRF/Security-Datasets` carries no potato
  or SeImpersonate capture at all). But the runbook is what decides whether that eventual run is
  worth anything, and it named a fixture that does not exist (`potato_sysmon1.jsonl`; it is
  `potato_sysmon1_tp.jsonl`), specified a target OS its own tool table cannot run on —
  JuicyPotato's DCOM route was fixed in Windows 10 1809 / Server 2019, which is why RoguePotato
  exists, so on any build modern enough to guarantee 4688 event version 2 the row meant to settle
  the `CreateProcessAsUser` vs `CreateProcessWithTokenW` question would silently not run — and
  asked for no attack producing a **true negative**, so a run following it would have promoted
  each TP to `captured` and stranded its TN at `vendor-documented`: a mixed-tier pair asserting a
  discrimination only half of it can support. It also never stated `check_near_miss`'s
  identical-key-set contract at the capture step, which cannot be satisfied once the host is gone.
  The firing table is now six rows, the three open items carry pre-committed predictions (the
  convention `2026-08-sysmon18-remote-pipe.md` reports against, so the record cannot be composed
  to fit the log), and a `Filing the result` section states per fixture what a result can promote
  — including that #246's own claim that closing it moves `token_theft_sysmon1_*` is wrong by
  citation, because that TP is a synthetic host (`WEB01`) and reaches `captured` only if replaced.
  Adds the `-`-placeholder outcome the runbook did not anticipate despite 401 of 1491 swept
  records hitting it, the missing `evtx-to-fixture.sh` stdout redirects, and the zircolite replay
  commands its sibling runbook already carried.

- **The potato field semantics are now settled on a cross-channel join, and both fixtures are
  captured records.** Extends the corpus work in #244: the sweep now covers all 278 EVTX rather
  than the 170 matching `sysmon|proc`, which adds 42 Security 4688 records and two more potato
  captures (RoguePotato, PrintSpoofer — six, not four), and the run record is one account rather
  than two. Three things follow. The `User`-is-the-child reading no longer rests on
  Sysmon-internal inference: the corpus holds one sample carrying
  **both** a Sysmon 1 and a Security 4688 for the same process creation, and there Sysmon's
  `User` matches 4688's *Target* while its `LogonId` matches `TargetLogonId` rather than
  `SubjectLogonId` — a numeric identifier carried independently by two providers. A question a
  `ParentUser` rule quietly depends on is now measured: `CreateProcessWithTokenW` is serviced by
  the Secondary Logon service in `svchost.exe`, so had seclogon created the payload rather than
  the tool, `ParentUser` would read SYSTEM and the rule would be inert — on all six captures the
  parent is the tool, with no reparenting, which also rules out the seclogon route to the Creator
  Subject caveat in `token_theft_process_target_subject_4688.yml`. And both potato fixtures are
  now captured records rather than hand-authored ones: the TP is the `cmd.exe` RogueWinRM spawned
  as SYSTEM from a LOCAL SERVICE context, the TN is a genuine PrintSpoofer run whose operator was
  already an interactive admin, so it changes the `ParentUser` value and nothing else about the
  event shape. `ParentUser` itself is still derived on both, and still says so
  (dotgibson/dotfiles-Defense#239).

- **`potato_security_4688.jsonl` was a three-key skeleton, and `token_theft_4688_*` were never
  checked against a real event.** The 4688 potato fixture carried `NewProcessName`,
  `SubjectUserName` and `SubjectUserSid` and omitted the twelve other fields every real 4688
  carries; it is rebuilt on the captured event-version-2 key set and field order, with the Target
  Subject block left **null on purpose** so it does not pre-judge #230. The `token_theft` 4688
  fixtures needed no change — their key set proved identical to six captured 4688s — and that
  rule **fired on real telemetry for the first time**, on a genuine token swap. Its
  pre-Windows-10 falsepositives note is measured now too: captured event-version-1 4688s carry no
  Target Subject block at all and the rule is correctly silent on them. One observation recorded
  rather than fixed — a captured 4688 can populate `TargetUserName`/`TargetDomainName`/
  `TargetLogonId` while `TargetUserSid` reads the null SID, and `TargetUserSid` is the only one of
  the four that rule can see. Five provenance rows move to `vendor-documented`; none reaches
  `captured`, because none of this is first-party.

- **The "a rule naming both channels' fields nulls under either pipeline" claim was false, in
  all six places it appeared.** Repeated by the `potato_seimpersonate` pair, the T1486
  `mass_file_encryption` pair, `host_recon_command_burst`, and twice in `detections/README.md`
  — where it is cited as precedent — the claim was that a pysigma pipeline unable to resolve a
  field drops the whole rule. Measured with the CI pins (`sigma-cli 3.0.2`, `pysigma 1.5.0`):
  it does not. Such a rule compiles under both pipelines with the unresolvable field passed
  through unmapped, and an `OR` of the two field sets fires correctly on each channel. What
  actually makes one rule insufficient is that **the logsource resolves to one EventID per
  pipeline** — `category: process_creation` becomes `EventID=1` under `sysmon` and `4688`
  under `windows-audit`, whichever rule you compile — so a single compiled search covers a
  single channel regardless of the fields it names. The per-channel split is still correct;
  only the stated reason was wrong, and the corrected reason is now what each rule gives.

- **The correlation rules' grouping rationale re-derived
  (`host_recon_command_burst`, `service_stop_burst`).** Their reason for grouping by
  `Computer` inherited the same false mechanism, plus a second error #239 exposed: it named
  Security-4688 `SubjectUserName` and Sysmon-1 `User` as two spellings of one actor. They are
  different principals — `SubjectUserName` is the creator, `User` is the new process — so the
  fields were never counterparts. Measured behaviour is worse than the claim: `group-by`
  fields are passed through **completely unmapped** by both pipelines (`SubjectUserName`
  survives verbatim under `sysmon`) while detection fields *are* mapped, so an account-keyed
  correlation would compile and then bucket every event under one null key, silently voiding
  the threshold rather than failing visibly. `Computer` is now justified on its merits rather
  than as a workaround: a burst is a host-level phenomenon, one operator's burst spans
  identities (land → recon → escalate → recon, the sequence in the RottenPotato webshell
  capture), and an account key would split it into sub-threshold buckets while handing the
  operator a trivial evasion. Actor grouping is reachable post-#239 (`SubjectUserName` /
  `ParentUser`) but would gate the rules on Sysmon 13+ for a reason unrelated to what they
  detect. `service_stop_burst`, which carried no rationale at all, now states one.

- **`check-fixture-provenance.sh` no longer claims every fixture is `unverified`.** Stale
  since `aa02c28`; the ledger has carried `vendor-documented` rows since. Rewritten to
  describe why the distribution is deliberately not gated, without a count that goes stale
  again.

- **`potato_seimpersonate_sysmon_1` was keyed on the wrong field and had never fired on a
  potato (#239).** The rule and `detections/README.md` described it as the Sysmon half of a
  per-channel pair with `potato_seimpersonate_4688`, one shape on two channels. It was not.
  4688's `SubjectUserName` is the account that *created* the process; Sysmon 1's `User` is the
  account of the *new* process. The two agree on an ordinary service-spawns-shell event, which
  is why the pair looked like a twin and why its fixture passed — and they diverge on a
  successful potato, which is the entire technique. So the rule went silent at exactly the
  moment its twin fired, and a host forwarding only Sysmon read as covered for T1134.001 in
  both `detections/README.md` and `detections/navigator/COVERAGE.md` while seeing nothing.
  Measured rather than argued: replayed against four real potato captures on three hosts
  (RogueWinRM, NetworkServiceExploit, RottenPotato from an IIS webshell, EfsPotato) from the
  pinned EVTX corpus, the shipped rule fired on none of them. The selection moves to
  `ParentUser`, which is `SubjectUserName`'s actual counterpart, and the corrected rule fires
  on the two captures whose payload is a named shell. The pairing claim in both rules and in
  `detections/README.md` is now true rather than merely stated. `ParentUser` needs Sysmon
  13.00+, which is a real ingestion constraint and is written into the rule instead of
  assumed — on an older build the field is absent and the selection is silently unsatisfiable
  rather than noisy. Full measurement, and what it does not settle, in
  `docker/validation/labruns/2026-08-potato-sysmon1-user-semantics.md`. The 4688 half is
  untouched and still unconfirmed on a real potato; the first-party run is tracked as
  dotgibson/dotfiles-Defense#246.
  Fixture corrected to the measured shape (it carried no `ParentUser` key at all) and renamed
  to `potato_sysmon1_tp.jsonl`, and the pair gains its first true negative.

- **`make core-check` reported fleet drift from an empty variable.** It printed
  "gh not installed — cannot query upstream tags" and then queried anyway; `gh` failing
  left `upstream_ver` empty, which is never equal to `local_ver`, so it announced
  `• vendored core is 5.4.1, upstream is  — a sync from dotfiles-core is owed`. A
  confidently wrong answer about drift, which is worse than the `127` the same defect
  causes elsewhere. The guard and the query are now one recipe line, and an empty upstream
  is its own branch: it reports **drift UNKNOWN, not current** and exits 1, rather than
  guessing. Found by `_core_make_gate_hits` (dotgibson/dotfiles-core#775), not by eye.

- **`make markdown` announced a skip and then ran anyway.** Each `make` recipe line runs
  in its own shell, so the guard's `exit 0` only ended that line: without `npx` it printed
  "npx not available — skipping markdown" and then ran `npx`, exiting `127`. Collapsed
  into one recipe line, so the skip is a real skip (dotgibson/dotfiles-core#775 — the same
  defect in six other fleet repos). `MD_FILES` was already correct here, so only the guard
  needed fixing, not the scope. An unreadable `MARKDOWNLINT_VERSION` now **fails** rather
  than silently linting unpinned — "same version as CI" is this target's whole claim.
- `.markdownlint.jsonc`'s header claimed this config was "the local README check" and that
  "CI in this repo gates its own code, not its Markdown". Both were true when written;
  dotgibson/dotfiles-core#592 made the markdown leg blocking and it covers all 21
  repo-owned files, not just the README.

### Changed

- **`htpx.pin` → `97ebaf76ebd8` (3.4.0+9, untagged — htpx#157/#161).** Catches the pin up with
  upstream `main` (drift issue #384), picking up four attacks added since `adc4e040`: the
  autologon-creds pair (`autologon-creds-registry` ↔ `autologon-creds-sysmon13`), the
  DCSync-rights pair (`dcsync-rights-writedacl` ↔ `dcsync-rights-5136`), the `osint-username-enum`
  red entry, and htpx#161's `azure-diagnostic-settings-disable` ↔ `azure-diagnostic-settings-activity`
  pair. `HTPX-COVERAGE.md`, `PURPLE-LOOP.md` and `EMULATION-PLANS.md` regenerate off the new pin
  (118→122 attacks). All four land as honest non-closed states — three as *no detection here (by
  design)* (companion-only analytics with no replay plane in `docker/validation/`) and
  `osint-username-enum` as *unpaired upstream* (off-estate OSINT with no defender telemetry;
  1→2 unpaired). No Sigma rule is fabricated for any of them; the closed count is unchanged at 97.
  This pin deliberately does not track Offense's `companion.lock` or htpx's release tags — the bump
  is a reviewed decision, which is the whole point of the coverage diff. Closes #384.

- **`htpx.pin` → `1df2f577c459` (3.4.0+4, untagged — the cloud attack track, htpx#154).**
  Picks up htpx's 8 new AWS + Azure/Entra red↔blue pairs (SSM exec, Secrets Manager dump,
  CloudTrail tampering, IMDS creds; AzureHound, managed-identity token, storage exfil,
  Automation runbook) and the cert-track tags from #153. `HTPX-COVERAGE.md` (109→117 blue
  entries) and `PURPLE-LOOP.md` (110→118 attacks) regenerate off the new pin. All 8 land as
  *no detection here (by design)* — they are companion-only CloudTrail/KQL analytics with no
  replay plane in `docker/validation/`, the same honest state as the existing cloud entries
  and `adaptix-http-beacon`; no Sigma rule is fabricated for them. Closed/unproven counts
  unchanged. `/scoreboard` on dotfiles-web reads the regenerated `PURPLE-LOOP.md`.

- **`claude-routines.yml` is a short caller of dotfiles-core's reusable workflow.** It
  schedules `/detection-review` and `/coverage-gap` as before, but each job now calls
  `claude-routines-call.yml@v7`, which owns the runner, the pinned Claude Code version and
  the checkout. Each run's `--allowedTools` now comes from the routine's own
  `allowed-tools:` frontmatter instead of a copy in the workflow. Both jobs used to grant
  bare `Bash`; they now get only the commands each routine declares.

- **`sigma-validation.yml` runs on every PR, so its two jobs can join the ruleset.**
  The ruleset on `main` requires `sigma validate + compile` but not the host-plane job
  (`sigma rules fire on synthetic event logs`) or the cloud-plane job
  (`cloud sigma rules fire on synthetic events (nested-field plane)`), and both were
  path-filtered on `pull_request`, which rules them out: a path-filtered required check
  never reports on a PR that misses its paths, and that PR never merges (#213). So #354
  merged with the host plane failing, and `main` stayed red for four days. A Renovate PR
  with auto-merge on makes the gap concrete: it squashes the moment the compile gate is
  green, red validation or not. The filter goes, exactly as `sigma.yml` did it. Both jobs
  are pure CPU on a checkout and run in a few minutes. `push` stays filtered. Adding the
  two contexts to the ruleset is a repo-settings change and is not in this diff.

- **The Sigma toolchain pins moved where Renovate can see them (#322).** pySigma,
  pyparsing, sigma-cli and the three backends were strings inside `sigma.yml`'s `run:` line,
  so nothing noticed when they aged. They now live in `detections/requirements.txt`, which
  the sigma gate installs with `-r`, the cloud validation plane with `-c`, and the README's
  local block with `-r`. `check-readme-gates.sh` gains a fourth assertion that the block
  reads the same file as CI, because the block no longer shows versions inline.
  `renovate.json` also watches `docker/validation/zircolite-constraints.txt` and groups every
  bump into one `ci(deps)` PR, since the packages are coupled. A bump that turns the hard
  gate red is that PR's intended outcome.

- **`bootstrap.sh` is the fleet's pilot of Core's bootstrap driver, `blib_main`**
  (dotgibson/dotfiles-core#976). The shared half of every bootstrap — the flag loop, the
  escalator, the Core symlink surface, the band-85 role stage, the managed `~/.zshrc`, the
  closing report — now runs from one definition in `core/lib/bootstrap-lib.sh`; this file
  declares what it is (`BOOTSTRAP_ROLE=defense`, `BOOTSTRAP_LOGIN_SHELL=0`) and keeps only
  what is genuinely Defense's: the forensics host-tool probe (`bootstrap_check`, behind
  `--no-check` via `bootstrap_flag`) and the closing case-data note plus the login-shell
  guard, which is now Core's `blib_login_shell_hint` (Offense carried the same one). The
  hand-rolled band-85 stage is gone — `blib_link_role_layer` wires `85-defense.zsh` and
  `defense/templates` and drops the stale pre-v4 link, exactly as before. Three things the
  driver gives this repo for free: `--only zsh,git` in the space form (the old `for a in
  "$@"` loop could only parse `--only=zsh,git`), `-n` for `--dry-run`, and the local `core/`
  pre-commit guard on a fresh clone. One convention change: an unknown flag exits **2**
  (usage error), not 1, which stays for real failures. Everything else on the box is
  byte-identical: same links, same loader, same closing lines, same exit codes.

- **`bootstrap.sh` closes on Core's failure tally instead of over it** (dotgibson/dotfiles-core#973).
  This bootstrap installs nothing and escalates nothing, so it had no failure ledger — and
  none of its own steps needs one; the tool probe is report-only by design. But the shared
  scaffold it calls records *its* failures (a tpm clone behind a proxy) into the lib's array
  as it goes, and this script then printed "Defense bootstrap complete" regardless. The closing
  block now runs `blib_failures_report`, says "finished WITH the misses above" when there were
  any, and a new `--strict` turns that into exit 1; without it the exit code is unchanged, as
  befits a report-only script. Core's §5f ledger exempts this repo from `blib_note_fail` and
  `blib_resolve_su` with those reasons, so this is the last row the fleet ratchet had open.

- **`detections/htpx.pin` -> v3.2.0 (`6358a8df8661`).** A plain bump, on the drift bot's
  weekly report (#277). Upstream's v3.2.0 closes the corpus's Azure asymmetry — every Azure
  pair before it sat on the Entra/M365 identity plane, none on the resource plane — with two
  new pairs: `azure-vm-runcommand` <-> `azure-runcommand-activity` (T1651, Activity Log) and
  `azure-keyvault-secret-dump` <-> `azure-keyvault-audit` (T1555.006, Key Vault
  `AuditEvent`). **No rule here changed and none needed to:** nothing this repo names was
  renamed or retired, so every claim still resolves and the claim gate was green before and
  after. The report diff is the whole content of the bump — the two entries land in
  *"htpx blue entries nothing here claims"*, moving the boundary from 103 blue entries to
  105 with the 96 claimed here unchanged.

  That two-row gap is **recorded, not accepted by default**. This repo covers the AWS and
  GCP resource planes (`aws_snapshot_share_external`, `gcp_service_account_key_created`, and
  their siblings) and the Azure *identity* plane, so the missing Azure resource-plane
  telemetry — `AzureActivity`, and Key Vault `AuditEvent`, which is a diagnostic setting an
  estate has to switch on — is the same asymmetry upstream just fixed, seen from this side.
  It is a coverage candidate, filed as #280 rather than smuggled into a pin bump: a bump
  whose diff is only the pin and the generated report is reviewable at a glance, and one
  that also ships two new Azure rules is not.

- **Five rules matched one spelling of an action that has more than one.** Each was evadable by
  a caller who reached the same outcome through the sibling API, and the corpus review (#261)
  found them together. `gcp_service_account_key_created` selected only
  `CreateServiceAccountKey`, missing `UploadServiceAccountKey` — the caller brings their own
  public key, so the private half never transits Google at all, which is the version an attacker
  prefers. `okta_mfa_factor_reset` did not select `user.mfa.factor.suspend`, Okta's own
  suspected-compromise action, which takes a factor out of use without deactivating it. (The
  review also proposed a singular `user.mfa.factor.reset`; Okta defines no such event type, a
  single-factor reset emits `deactivate`, and the rule now records that so it is not re-raised.)
  `github_credential_backdoor` did not see `integration_installation.create` — installing a
  GitHub App mints an installation token for as long as the install stands, the quietest durable
  credential of the three the rule now covers. `gitlab_token_backdoor` was missing the two
  group-scoped token events, the widest blast radius of the set. `vault_approle_backdoor` matched
  `auth/approle/role/` literally, so a role minted under an already-enabled jwt, kubernetes, aws
  or token backend — the same durable machine identity, one path over — walked past it; it now
  matches the role path under every backend.

- **The Kubernetes escape rule's hostPath branch matched only the literal `/`.** A mount of
  `/var/run/docker.sock`, `/run/containerd`, `/proc`, `/etc`, `/root` or `/var/lib/kubelet` is a
  node takeover on its own and produced no alert. Now the root mount plus a prefix list, with
  `hostIPC` added as a scalar branch beside `hostPID`. `hostNetwork` was considered and declined
  in the rule: it is not an escape by itself and it is precisely the CNI/node-agent request the
  rule's own false positives name. The documented array-traversal caveat is unchanged and still
  governs the two array-keyed branches.

- **`snowflake_network_policy_change` fired on statements that read a policy.** It excluded
  `SHOW` but not `DESCRIBE`/`DESC`. `filter_show` is now `filter_readonly` and covers both.
  `GRANT ... ON NETWORK POLICY` stays selected on purpose — it changes no allowlist, but a
  `GRANT OWNERSHIP` on the enforced policy is the step before an attacker can alter it.

- **Four proposals from the same review were declined, in the rules themselves.** A decline that
  lives only in an issue gets re-proposed next cycle. `sudo_root_shell` keeps `comm` and its
  interpreter list: `exe` resolves symlinks, so an `exe|endswith` list silently loses hosts where
  `/bin/sh` is dash or `python3` is `python3.14`, and dropping the list turns a detection into a
  log of every command run through sudo — the GTFOBins escapes it is accused of missing exec a
  listed shell as a child and are caught there. `k8s_clusteradmin_binding` does not gain
  `verb: [escalate, bind]`: those are RBAC authorization verbs, never the verb of an audit event,
  so the selection would match nothing while reading as coverage. `jenkins_job_backdoor` does not
  add `config.xml`: the Audit Trail plugin's default pattern does not log it, and the logged line
  carries no HTTP method, so the branch could not separate the malicious POST from the routine
  GET. `jenkins_api_token_created` keeps no filter block: this corpus has no verified Jenkins
  actor field, and inventing one produces a filter that passes its own fixture and matches
  nothing in production — the hazard `fixture-provenance.tsv` exists to expose.

### Added

- **MSBuild inline-task execution — `detections/sigma/stealth/msbuild_inline_task_execution.yml`
  (T1127.001), the first of the proxy-execution LOLBins #367 flagged.** MSBuild compiling an
  inline-task project is a signed, trusted-binary AWL/AppLocker bypass. The rule keys on the
  *target*, not the binary, the way the existing `lolbin_proxy_execution_suspicious_target`
  rule does, through two ORed arms: the project file read from where a project never lives
  (a URL, a UNC path, `\Users\Public\`, `%PUBLIC%`, `\ProgramData\`), or a custom `/logger:`
  DLL loaded from a temp/AppData/user-writable dir. `filter_build_tooling` drops MSBuild
  spawned by Visual Studio / `dotnet` (by full parent path, suppressing both arms). It
  **deliberately omits** a bare `\Users\` arm (a developer's source tree lives there), and —
  after the #393 review — keeps `\Temp\`/`AppData`/`%TEMP%` out of the *project* arm too,
  because those double as build-output dirs and a `/flp:LogFile=%TEMP%\…` path is not code
  execution; the `logger:` arm is where a temp path proves a loaded assembly.
  Ships three captured-shape TP fixtures (Public-dir drop, `/logger:` DLL in `\Windows\Temp\`,
  UNC) and a three-event TN (a UNC build the filter silences; a source-tree `.csproj` the
  omitted `\Users\` arm lets pass; and the output-only `/flp:LogFile=C:\Temp\…` case no arm
  matches). **New alerting behaviour** — `filter_build_tooling` needs a live-SIEM parent list
  before this runs quiet; three blind spots are documented in the rule (a path-less
  `MSBuild.exe foo.xml` in CWD, `@response.rsp` files, and a bare project run straight from
  `%TEMP%`). Stealth coverage moves 6→7 techniques, 7→8 rules. Companions
  (InstallUtil/regasm/hh.exe) and #367's three scoping asymmetries are left for review.
- **Emulation-plan detection packs — `detections/emulation-plans.sh` + generated
  `EMULATION-PLANS.md`.** For each htpx emulation plan (an ordered chain of red attacks mapped
  to a threat actor, new in htpx#155), the per-actor *detection pack*: walk the chain step by
  step and attach each step's purple-loop verdict, so the report answers "run this whole actor
  chain — which steps do I catch and prove, and which am I blind to?". It defines **no** new
  classification: the status is read from `purple-loop.sh --list` (itself the drift-gated join
  of the pinned corpus, `HTPX-COVERAGE.md` and the validation manifests) and the plans come
  from the same pinned corpus — the fourth reader of the one htpx fetch, drift-gated with
  `--check` in `make htpx` and the sigma workflow. At the 3.4.0+5 pin the two shipped plans
  land as `ransomware-affiliate` 11/13 steps closed end-to-end (2 claimed-but-unproven) and
  `entra-azure-intrusion` 4/8 closed (1 unproven, 3 blind here by design — the cloud slice has
  companion-only analytics and no replay plane). `detections/htpx.pin` bumped 1df2f57→adc4e04
  (3.4.0+4 → +5) to bring `plans/` into the pinned checkout; the existing coverage and
  purple-loop reports change only in their pin-header line (entries/ is untouched by #155).
- **SMB-named-pipe C2 beacon detection — the host-plane half of the C2 quick-start pack.**
  `detections/sigma/command_and_control/smb_beacon_named_pipe_sysmon_17_18.yml` (the first rule
  under a new `command_and_control/` tactic directory) reads Sysmon PipeEvent 17/18 for the
  default Cobalt-Strike-lineage beacon pipe names (`postex_`/`msagent_`/`status_`/`MSSE-`) that
  AdaptixC2 and other CS-derived SMB/TCP beacons reuse out of the box — the egress-less,
  peer-linked C2 channel. Pairs with htpx `adaptix-smb-beacon` ↔ `smb-beacon-namedpipe`. It is
  deliberately the one IOC-shaped rule in the corpus: default pipe names are the
  highest-fidelity *start* and an operator defeats them with a custom name in the listener
  profile, so the rule's own description and `falsepositives` say so, and the durable topology
  signal is left to the 5145/proxy plane the blue entry describes. `detections/sysmon/sysmonconfig-detection-lab.xml`
  gains the four pipe-name patterns (or the rule sees nothing), with TP/TN replay fixtures under
  `docker/validation/sigma-fixtures/` (rule fires on the default names, stays silent on benign
  near-misses). The two fixtures sit at `unverified` in `fixture-provenance.tsv` until a beacon is
  filmed on the lab (`dotfiles-Offense` `c2up adaptix`). SIEM, navigator coverage and the
  methodology map are regenerated/updated alongside. The htpx-pinned side (coverage roll-up,
  purple-loop closure) follows the next `htpx.pin` bump.

- **Purple-loop harness — `detections/purple-loop.sh` + generated `detections/PURPLE-LOOP.md`.**
  Closes the purple loop in one artifact: one row per htpx **attack**, traced the whole way
  round — attack → the detection it pairs with → the rule here that implements it → the replay
  fixture that proves the rule fires. It is a *join* of three things already in the tree (the
  red→blue pairing from the pinned corpus, the blue→rule claim from `HTPX-COVERAGE.md`, and the
  rule→proof manifests under `docker/validation/`), so it defines no new notion of a claim —
  the same concern `check-htpx-pairing.sh` documents. Each attack is classed *closed* (proven
  to fire), *claimed-but-unproven* (a detection exists but no replay fires it — the Sentinel/
  Splunk analytics), *no detection here* (out of scope by design) or *declared unpaired
  upstream*. At the v3.3.0 pin: **96 of 103 pairable attacks proven end-to-end (93%)**. Drift-
  gated by `sigma.yml` and `make htpx` (`--check`), regenerated with `make purple-loop`;
  `--run <attack>` fires an attack's proof fixtures through the real validation runners (the
  three runners gained an overridable `MANIFEST` so a filtered subset can run with no copied
  logic), and `--plan` prints what it would fire. Tests in `tests/test-purple-loop.sh`
  (18 checks). The roadmap's purple-loop item.

- **`dc_account_pkinit_non_dc_4768` — the ESC8 end state `DEFENSE-METHODOLOGY.md` recorded
  as an open gap.** A 4768 for a domain controller's machine account with certificate
  pre-authentication (PreAuthType 16, PKINIT) from a client address that is not a DC. The
  invariant is that a DC's own account should only ever obtain a TGT from a DC address; a
  certificate issued to `DC01$` and used from a member server is the coercion → relay → CA
  web enrollment chain reaching its goal, and the 4662 pair cannot see it
  (`dcsync_replication_4662` drops `$` subjects, `dcsync_non_dc_machine_account_4662`
  allowlists the real DCs, and 4662 has no source address). Tagged T1649 only: the event is
  the certificate being used as a credential, not the DCSync that follows. `experimental`,
  `high`, with two DEPLOY-REQUIRED lists — the DC accounts in the selection (inert until
  filled, the `unconstrained_delegation_4624` caveat) and the DC addresses in
  `filter_dc_sources`. Its false-positive profile is **unmeasured**: the lab has captured
  no DC-account PKINIT, so the `falsepositives` (RODCs, re-addressed DCs, DC-to-DC Kerberos
  through a load balancer, machine-certificate PKINIT on a DC) are stated as hypotheses to
  check, and the methodology now says the logon side is written and stays experimental
  until a lab run measures them. TP + TN fixtures are `vendor-documented` from Microsoft's
  4768 reference; the certificate values are synthetic.
- **LOLBin proxy execution gets its first rule, and `stealth/` opens as a directory (#352).**
  The weekly coverage-gap routine found no hole against the methodology and ranked one
  authorable frontier: system-binary proxy execution, named in the methodology as "LOLBAS:
  no detection yet" and sitting in neither the `known-absent` marker nor the declined
  ledger. `stealth/lolbin_proxy_execution_suspicious_target` closes it on the
  process-creation feed the `host_recon_*` and `token_theft_*` rules already read: rundll32
  and regsvr32 fire only with a co-occurring attacker-controlled target (URL, scriptlet, UNC
  path, user-writable directory - the gating #351 put on the 4698 LOLBin arm), mshta is
  bare, and `filter_vendor_installers` is the one `DEPLOY-REQUIRED` placeholder, keyed on the
  parent's full path - a basename match would let a renamed launcher in a user-writable
  directory silence every arm, and a fifth fixture holds that bypass open as a true positive
  (#365 review). `http` is anchored on the scheme rather than on a delimiter as in 4698, because
  `regsvr32 /s winhttp.dll` is a real installer step; the TN carries that exact near-miss so
  a bare `http` can never come back unnoticed. Four single-event TPs, one per arm, share one
  five-event TN; all five fixtures are `unverified` - public LOLBAS command forms on a
  synthetic event shape, since no capture of these binaries exists in the corpus. No htpx
  entry pairs with it, so it lands under "Sigma techniques no htpx entry covers".
  `gen-siem.sh`'s `WIN_DIRS` gains `stealth`: that explicit list would otherwise have dropped
  the new directory from the Splunk form without a word.
  Ledger: `Stealth TA0005 3 | 6 -> 6 | 7`; corpus 125 -> 126 rules, 149 -> 150 documents,
  87 -> 90 techniques, 24 -> 25 logsource directories; `HTPX-COVERAGE.md` 26 -> 29 techniques
  with no htpx entry. The methodology's Stealth paragraph records the first move of its
  technique count since #225.
- **`check-readme-tables.sh` — the README's rule and deploy-time tables are now gated
  (#314).** Same argument `check-readme-gates.sh` makes about the other half of the file:
  *"the README is load-bearing documentation, so it gets a gate like the rest of the
  load-bearing artifacts."* Nothing tied these tables to `detections/sigma/`, so they
  drifted — twelve rules carried a `DEPLOY-REQUIRED` marker with no row in the deploy-time
  table, and three had no row in any per-directory table.
  Four assertions, both directions on both tables. The deploy direction is the expensive
  one: the table's own preamble says the marker *"isn't enforcement, so this is the
  discoverable checklist instead"*, so a rule missing from it ships with an unfilled
  placeholder nobody was told about — the failure half those rules' comments describe at
  length. A phantom row is worse, sending an operator to fill a placeholder that is not
  there. The rule-table direction is about honesty of scale: the `cloud/` table listed one
  of three GCP rules, so GCP read as a third of what shipped.
  It locates the tables by heading text and **fails** rather than passing if a heading
  moves, because a silent pass would report a clean bill for a table it never read — the
  same posture as keying `splunk-precedence-allowlist.tsv` on stanza title. Each of the
  four assertions plus the heading guard was verified to fire by mutating the README, so
  the gate is demonstrated rather than assumed. Wired into `make methodology`, `make
  sigma` and `sigma.yml` (thirteen hard checks become fourteen), and `check-readme-gates.sh`
  required it to document itself.
- **`gcp_gce_metadata_startup_script` — the first rule on GCP's resource plane (T1651,
  #305).** Every GCP rule here was identity or logging plane (T1098, T1098.001,
  T1685.002); the resource plane had nothing, the same hole #280 closed for Azure. A
  `startup-script` key written into an instance's metadata is executed by the guest
  environment agent as root or SYSTEM at the next boot, so a stolen Compute Instance Admin
  token is remote code execution with no SSH key, no open port and no guest credential —
  and Compute **Admin Activity** logs are always on and cannot be disabled, which is the
  same cheapest-telemetry argument that put `azure_vm_run_command` first on Azure.
  Two shape decisions worth recording. The rule reads the **key-name delta**
  (`added_metadata_keys` / `modified_metadata_keys`) rather than the request, because
  Google redacts this call's metadata body by design — so the payload is not in the log and
  the key name is the only surviving signal. And the six key spellings are enumerated
  rather than matched on a `startup` substring: the `-url` forms fetch the script at boot,
  so its bytes never enter the log at all. `instances.reset` is deliberately *not* a second
  arm — benign alone, and requiring it would turn a patient attacker into a miss; it is the
  triage pivot instead, the same treatment `azure_vm_run_command` gives
  `runCommands/delete`. `project.setCommonInstanceMetadata` is named as a known adjacent
  path rather than guessed at.
  The metadata-delta field path is the soft spot and the fixtures say so: a captured Admin
  Activity entry spells it `instanceMetadataDelta.addedMetadataKeys` while Security Command
  Center's own sample filter for the same detection writes
  `instanceMetaData.addedMetadataKey`. The rule takes the captured spelling, snake_cased to
  the repo's `method_name`/`principal_email` convention, and the provenance rows stay
  `unverified` for exactly that reason. `gcp-gce-metadata-audit` leaves HTPX-COVERAGE.md's
  unclaimed table (99 → 100 claimed).

- **Targeted LDAP recon has a detection (#284).** T1087.002 / T1069.002 read as covered,
  but only through `sharphound_ldap_sweep_4662.yml`, a fan-out detector — a handful of
  revealing filters (`servicePrincipalName=*`, the `userAccountControl` bitfield match,
  `adminCount=1`) never trips it, and `ldap-recon-4662` was the one htpx blue entry nothing
  here claimed and nothing in the methodology declined. Two rules close it:
  `detections/sigma/discovery/ldap_recon_search_filter_1644.yml` keys on the search-filter
  content, which only 1644 carries, and says that 1644 is off by default;
  `ldap_recon_property_reads_4662.yml` is the fallback where it is not collected, counting
  the SPN / UAC property GUIDs those filters read. They are two files because the Sentinel
  / Elastic deploy forms mark a whole file unsupported when it holds a correlation, which
  would have dropped the primary arm with the fallback. Both fire on their fixtures under
  zircolite, the 4662 arm with a true negative past its threshold.

- **The README opens with a rendered terminal hero** (dotgibson/dotfiles-core#948).
  `assets/demo.gif` is filmed from `assets/demo.tape`, which dotfiles-core generates from
  one shared template for all nine OS and role repos — the same tour everywhere, plus the
  one command that is this repo's own: `core status` showing the role layer live over the
  OS layer. The tape is generated (edit dotfiles-core's `assets/hero.tape.in`, not the
  tape); re-render with `vhs assets/demo.tape` on a Debian box with this role layered on
  top after a prompt or tooling change, then `gifsicle -O3 --lossy=80 --colors 64` — the
  raw render is over Core's 2 MiB ceiling, the optimised one is not.

- **T1555.006 Cloud Secrets Management Stores — Key Vault bulk secret read, closing the Azure
  resource plane (#280).** `detections/sigma/cloud/azure_keyvault_bulk_secret_read.yml` is a
  base rule plus a `value_count` correlation: one identity reading many *distinct* secrets from
  a Key Vault inside a 15-minute bucket. The cloud twin of `vault_bulk_secret_read`, and the
  same argument holds — a healthy application re-reads its own small set, an attacker with a
  stolen token sweeps across unrelated ones. Breadth per identity, not read rate: a flat
  "more than N reads" is wrong in both directions at once, letting the automation principal
  that legitimately reads 200 secrets a run stay silent while a targeted grab of the ten
  highest-value secrets sails under the floor. It ships at the same threshold as its
  HashiCorp sibling so an analyst tuning one credential store starts from the same number in
  the other, and both say the flat floor is the starting point rather than the destination.

  **The identity claims are the part worth reading.** The correlation groups by
  `identity_claim_oid_g`, the objectidentifier claim, because it is the only caller field
  present for *both* a human and a service principal: `identity_claim_upn_s` is null for an
  SP, and `identity_claim_appid_g` is the APPLICATION — allowlist the Azure CLI's shared app
  id and you have exempted every CLI user in the tenant. The raw event from Microsoft's
  logging reference also shows why the resource-specific schema is a trap rather than a
  rename: in `AZKVAuditLogs` the flat columns collapse into one dynamic `Identity`, whose
  claims are keyed by their full XML-schema URIs
  (`http://schemas.xmlsoap.org/ws/2005/05/identity/claims/upn`), so `Identity.claim.upn`
  silently resolves to nothing. Only `appid` is a short key. The rule ships the
  AzureDiagnostics spelling — what the paired entry queries, and already flat enough for a
  correlation to group by — and names the translation.

  **Scoped to SecretGet, and unfiltered on result.** `SecretList`/`SecretListVersions` return
  names, not values; counting them into a breadth measure would let one legitimate inventory
  call inflate the score, so they stay out of the rule and stay in the triage guidance, where
  a List followed by a run of Gets is the drain in its clearest form. There is no `ResultType`
  filter for the same reason the Run Command rule carries no status arm: a burst of *denied*
  SecretGets across many secrets is a principal sweeping a vault it has no permission on,
  which is the sharper finding, and filtering to Success would drop exactly that.

  **Counting `requestUri_s` is an approximation, and the direction of its error is stated.**
  The paired entry's KQL recovers the secret name with `split(requestUri_s, "/")[4]`; Sigma
  has no such transform, so this counts distinct request URIs. The two differ when one caller
  reads the same secret at several explicit versions in a window — which inflates. It is sound
  because of the group-by: within one identity the client library and api-version are
  constant. The error runs toward more sensitivity, never less: it can produce a false
  positive, it cannot hide a sweep.

  Six fixture lines at `vendor-documented`, each verified individually — TP: two distinct
  secrets under one oid plus a Forbidden read; TN: the allowlisted oid, a `SecretList`, and a
  `KeyGet`. The Sentinel gap is named rather than papered over: the kusto backend cannot
  express a Sigma correlation, so `rules.generated.kql` carries this as UNSUPPORTED like its
  two siblings — and for this rule that points somewhere useful, because the paired htpx entry
  *is* the Sentinel implementation. The telemetry caveat is recorded too: unlike Activity Log,
  Key Vault `AuditEvent` is a diagnostic setting an estate has to switch on, so this rule is
  inert until it is, which is a collection gap rather than a detection one.

- **T1651 Cloud Administration Command — Azure Run Command, the first rule on this repo's
  Azure resource plane (#280).** `detections/sigma/cloud/azure_vm_run_command.yml` reads the
  Azure Activity Log for Run Command, the ARM call that executes an arbitrary script in a
  VM's guest as SYSTEM or root. A stolen Contributor token is therefore remote code execution
  with no guest credential, no RDP or SSH, and no packet the guest's own sensors can see.
  The gap it closes was invisible to a per-tactic coverage map: Azure was six pairs deep on
  the Entra/M365 *identity* plane and empty on the resource plane, while AWS and GCP reached
  both, so the provider read as covered until you sorted by plane. The htpx v3.2.0 bump is
  what surfaced it — upstream closed the same asymmetry from the red side, and both new blue
  entries landed in HTPX-COVERAGE.md's unclaimed table.

  **Both operation paths, because they are one capability under two names.** `runCommand/action`
  is the classic invoke; `runCommands/write` is the managed path that creates a child resource
  on the VM, and it is the stealthier half — a rule keyed on the invoke alone misses its own
  paired red, which is the mistake htpx fixed in `kerberoasting-4769`. Arc machines
  (`Microsoft.HybridCompute`) and scale-set instances are selected for the same reason:
  Run Command onto an on-prem host that happens to be Azure-joined is the case a defender is
  least expecting an Azure control plane to reach. `runCommands/delete` is deliberately NOT
  selected — that is the attacker's cleanup, not the execution, and alerting on it would fire
  on every routine teardown and invert what the rule means. It stays the triage pivot: a write
  and a delete against the same `_ResourceId` minutes apart is a script that ran and was tidied.

  **No status arm, diverging from the paired entry's KQL, and the divergence is the point.**
  That query filters `ActivityStatusValue` to Start/Started/Succeeded/Success. Microsoft
  documents the column as "Started, In Progress, Succeeded, Failed, Active, Resolved" while
  its own sample queries for the table use the short forms `Start` and `Success` — so the
  vocabulary is inconsistent in Microsoft's own references, and an allowlist over it is a
  guess that fails silently. Failed also belongs in the alert: an attacker denied by RBAC is
  a finding you can still get ahead of. The operation is the invariant, so the operation is
  the whole selection; deduplicate in the SIEM by `Caller` and `_ResourceId`, where it cannot
  cost a detection.

  **The fixtures reached `vendor-documented`, and the checking changed the rule twice.** All
  five AzureActivity columns are confirmed against the Azure Monitor table reference, and the
  UPPERCASE operation casing is settled by that table's own sample page: the sample using the
  case-*sensitive* `==` writes `MICROSOFT.COMPUTE/VIRTUALMACHINES/WRITE`, while every
  mixed-case sample reaches for the case-insensitive `has`. Casing is load-bearing for exactly
  one deploy form — `sigma convert` compiles this to `in~` for Sentinel and `IN` for Splunk,
  both case-insensitive, but Lucene against a keyword field is not. Four of the five operation
  strings are confirmed verbatim (Compute RBAC permissions page; the documented RBAC
  requirement of `az vm run-command create`; the scale-set and Arc REST references, which
  print the resource type in their sample responses); the scale-set *invoke* is flagged in the
  rule as the one line this repo has not confirmed. Checking also corrected the
  `filter_ops_automation` guidance: Microsoft documents `Caller` as a GUID, and the table's own
  sample filters humans with `Caller has "@"` — so an automation identity must be allowlisted
  by object GUID, and a UPN-shaped entry for a service principal matches nothing while looking
  filled in.

  Seven fixture lines, each proving one decision: the TP covers the invoke, the managed write
  under a non-Started status, a *failed* invoke, and the Arc path; the TN covers the allowlisted
  caller, the delete, and the read. Every line verified individually against the rule.
  `make check`, `make attack-tags`, and `make htpx` green — the pairing gate now resolves 99
  reference URLs across 97 blue entries, and `azure-runcommand-activity` moves out of
  HTPX-COVERAGE.md's unclaimed table. DEFENSE-METHODOLOGY.md gains the resource-plane axis and
  names Azure Activity Log as a data source; the Key Vault half of #280 stays open, second
  because its telemetry is a diagnostic setting rather than on by default.

- **T1537 Transfer Data to Cloud Account — `detections/sigma/cloud/aws_snapshot_share_external.yml`
  (#262).** The corpus had no detection for exfil that never crosses an egress boundary. An
  attacker snapshots a volume, grants restore rights to an account they control, and copies it
  from there; the bytes move inside AWS's own address space over AWS's own APIs, so the wire
  plane, DLP, and `aws_s3_bulk_exfil`'s object-read volume signal all stay quiet. Both existing
  Exfiltration rules key on crossing an external boundary — `slack_external_shared_channel` on an
  invite out, `snowflake_data_unload` on `COPY INTO` an external location — and T1537 is
  definitionally the case that does not, so this is the one exfil family that had no
  representative at all rather than thin coverage of a covered one.

  It is the inverse of the two CloudTrail rules beside it. `ModifySnapshotAttribute`,
  `ModifyImageAttribute` and the RDS pair are MANAGEMENT events, in every trail by default, where
  `aws_s3_bulk_exfil` and `aws_data_destruction` both go half-blind without S3 data-event logging.
  So it needs no new telemetry — which is why it was authorable at all, and what separates it from
  every entry in the declined ledger, each of which is blocked on telemetry the estate lacks.

  Two tiers, because only one needs tuning. A grant to `group: all` is public, fires with no
  allowlist, and is correct on day one; a grant to a named account is a finding only once
  `filter_own_accounts` holds your own account IDs. The condition puts the public arm OUTSIDE the
  filter deliberately, which is recorded in `detections/siem/splunk-precedence-allowlist.tsv`
  because the compiled SPL relies on search-command precedence to bind it — traced, not assumed.

  Keyed on the `.add.` path rather than the bare verb, which scopes out two non-events at once:
  `ModifySnapshotAttribute` also sets a description, and the `remove` half of the same call is the
  attacker's cleanup. Both are proven inert by the true-negative fixture, alongside a share to an
  allowlisted account. Its blind spot is stated in the rule: the attacker's `CopySnapshot` runs in
  THEIR account and never reaches the victim's trail — the same geometry that keeps `CopyObject`
  out of the S3 rule — and a share -> copy -> un-share sequence leaves a clean permission list, so
  a posture sweep over currently-shared snapshots is not a substitute for the event stream.

- **Two backend-typing fixes on the T1537 rule, and the gate divergence they exposed
  (review feedback on #268).** The allowlist's AWS account IDs were unquoted, which is the
  convention every `EventID` in this corpus follows — but an account ID is a STRING that
  happens to be all digits, so the Sentinel form compiled `== 111122223333` against a string
  field and the allowlist silently suppressed nothing. Splunk and Lucene are untyped and
  were unaffected, which is what made it easy to miss. They are quoted now, and the
  `number_as_string` validator that objects is excluded for this one rule id in
  `detections/sigma-validation-config.yml` rather than corpus-wide, so a genuinely
  mis-typed `EventID` elsewhere still fails.

  The `'*'` wildcard standing in for "field is present" was the second: it compiles to
  `startswith ""` in KQL, a tautology for any string and wrong against `valuesToAdd`, which
  CloudTrail emits as a JSON array. `|exists: true` gives each backend its real existence
  test — `isnotempty()`, `_exists_:`, `=*`. `docker/validation/sigma_eval.py` gained
  `SigmaExists` support to match, since it raised rather than guessing.

  Both were invisible to the rule's own true-negative fixture, because that fixture runs
  through the Python evaluator and not through a backend — precisely the hazard
  `fixture-provenance.tsv`'s header describes, reached from a new direction.

  `detections/check-attack-tags.sh` ran `sigma check` with NO config, so it enabled every
  validator and honoured no exclusions. A per-rule exclusion therefore passed the hermetic
  lint and failed here, reported as an ATT&CK-tag error it was not. It now reuses
  `sigma-validation-config.yml` with only the `-attacktag` line stripped — that line exists
  to keep the hermetic lint off the network, and this gate has the pinned bundle injected
  already. Verified the tag validator still fires by tagging a rule `attack.t9999`.

- **`detections/htpx.pin` -> v3.1.0 (`7ea71779365c`).** Carries the
  `aws-snapshot-share-exfil` <-> `aws-snapshot-share-cloudtrail` pair the rule above names.
  Authored red-first upstream (dotgibson/htpx#115) so the purple loop closed before the rule
  existed, rather than shipping the corpus's only unpaired rule.

- **Seven rules that named a benign false positive in prose now carry the filter block to
  suppress it.** Each documented the noise and left the reader to hand-edit the rule:
  `shadow_credentials_keycredentiallink_5136` (`filter_whfb` — the rule prescribed a Windows
  Hello allowlist its detection never implemented, so in any WHfB tenant this `high` rule fired
  on every legitimate key enrollment; the on-prem key-trust self-write, where Subject equals the
  object, is named as needing a SIEM-side comparison Sigma cannot express),
  `gcp_service_account_key_created` (`filter_iac`, for parity with its GCP siblings),
  `harbor_robot_account_created` (`filter_provisioning`), `entra_directory_role_grant`
  (`filter_iga` — PIM/IGA automation, with a note NOT to allowlist the PIM service whose
  operations the rule deliberately selects), `bitlocker_abuse_encryption` (`filter_provisioning`
  on the imaging task-sequence parent), `ldap_recon_explicit_creds_4648`
  (`filter_sweep_principals`, present in its sibling discovery rules but not here — the
  correlation's threshold is no substitute, a scanner clears it every cycle), and
  `github_self_hosted_runner_registered` (`filter_runner_provisioning`). Every one is a
  `DEPLOY-REQUIRED` stub with a true-negative fixture proving the exclusion works, so the
  validation advisory that listed rules with a filter and no true negative is now empty. The
  BitLocker rule's generated Splunk form mixes a top-level OR with the new NOT; the binding was
  traced and recorded in `splunk-precedence-allowlist.tsv` rather than left to precedence.

- **`\pipe\srvsvc` and `\pipe\epmapper` are read at last; EfsPotato and RoguePotato are watched on
  the mechanism plane.** `srvsvc_epmapper_pipe_impersonation_sysmon_17.yml` (id
  `563f2958-0d44-4138-884f-14d338d37cd9`) selects `EventType: CreatePipe` on a `PipeName` whose name
  NESTS either endpoint, closing the telemetry-ahead-of-detection hole #225 closed for `spoolss` and
  #229 for `atsvc`/`svcctl`/`efsrpc`. Two names, **one rule**: they share the invariant, the
  `EventType` pin, the absence of an `Image` key, the technique and both its tactics, and the
  false-positive story, which is the `svcctl`/`atsvc` case rather than the `efsrpc` one, where the
  split existed because the invariant genuinely differed. With this, every name the shipped config
  collects is either read or declined in writing.
  **The three questions #240 carried were re-derived, not inherited**, and the sweep was re-run from
  scratch because the original figures lived only in a config comment — a rule resting on a number
  recorded nowhere a reader could check is the circularity `fixture-provenance.tsv` exists to make
  visible. `docker/validation/labruns/2026-08-srvsvc-epmapper-pipe-creation.md` is the record: all
  278 EVTX of `sbousseaden/EVTX-ATTACK-SAMPLES` @`4ceed2f4`, `chainsaw 2.16.4`, **61 PipeEvent
  records** — the figure reproduces exactly.
  *Creation, not connection*, and for a **third** distinct reason, so neither sibling's argument
  carries across. Every nested pipe in the corpus produces exactly one 17 and one 18, tens of
  milliseconds apart: the 17 carries the tool's own `Image`, the 18 is the coerced service binding
  back as `Image=System` `ProcessId=4`, naming the victim. Dropping the pin takes the rule from 2
  matches to 4 and adds no attack it did not already see — only a misattributed second copy of each.
  So the pin buys deduplication and attribution and costs no coverage, where
  `coercion_efsrpc_pipe_sysmon_18`'s identical-looking pin is load-bearing against *volume* because
  lsass creates `\efsrpc` every boot. Both siblings now say so in their own descriptions.
  *The generic `\<x>\pipe\<y>` shape is rejected*, and the decisive objection turned out to be
  measured rather than argued. It is expressible without regex (`PipeName|contains: '\pipe\'`,
  since Sysmon renders one leading backslash and no `\Device\NamedPipe\` prefix) and on the create
  half it matches 3 of 61, all attacks — but the third is PrintSpoofer's nested `spoolss` pipe,
  which `spoolss_pipe_impersonation_sysmon_17` **already fires on**, so its marginal coverage over
  this corpus is **zero**. The ingestion objection stands separately: it needs unfiltered PipeEvent
  collection, so under the shipped `onmatch="include"` baseline it would see only the seven collected
  names — a much larger decision than a rule may make on the config's behalf. And 3-of-3 measures an
  attack-sample corpus, not an estate. It still misses GodPotato. Reopen condition recorded in the
  rule: if collection is ever widened past an include list, the generic form should *replace* this
  rule rather than sit beside it. For the same reason `spoolss` is deliberately absent from the name
  list — that rule's `contains: 'spoolss'` already matches the nested form, verified against the
  record, so adding it here would double-alert one attack.
  *No `filter_*` block, and the omission is the argument.* The legitimate creators make the **bare**
  `\srvsvc` and `\epmapper`, which the selection does not contain, so the narrowing does the work an
  exclusion would. #240's proposed `filter_legit: Image|endswith: '\svchost.exe'` is confirmed dead:
  the one legitimate `\epmapper` record is `Image=System`. A cosmetic filter would be that defect
  written twice. Consequently no `check-splunk-precedence.sh` row is needed — the compiled Splunk
  form is `EventType="CreatePipe" PipeName IN ("*\\pipe\\srvsvc*", "*\\pipe\\epmapper*")`, an OR
  list with no `NOT` beside it.
  **The fixtures are a provenance first for this repo.** `srvsvc_epmapper_pipe_17_tp.jsonl` is the
  two real create records transcribed **verbatim** from the corpus — the first pipe fixtures here
  whose *values*, not merely whose key set, come from the provider. They stay `vendor-documented`,
  not `captured`: `labruns/README.md` reserves that for first-party capture, and these are 2020–2021
  third-party builds. A true negative ships despite the rule having no `filter_*` — not required by
  any gate, but the `\pipe\` narrowing is the rule's entire thesis and nothing else would prove it
  discriminates; it changes exactly one value per line, `PipeName` nested to bare, holding `Image` at
  the TP's so the nesting is isolated as the sole discriminator.
  **Validation**: sigma efficacy 84/84 passed (42 with a true-negative), run against the pinned
  zircolite v3.7.6 — the new row fires on the transcribed EfsPotato and RoguePotato records and
  stays silent on the near-miss.
  **Two claims this repo was making are corrected.** The bare-`srvsvc` traffic was described as
  "five … ordinary share enumeration … from `Image=System`" — four of the five are `Image=System`
  and the fifth is `wmiprvse.exe`, and they come from three different capture types plus a kekeo
  capture. And "3 of 61 records" for the nested shape counts *pipes*; it is 6 records over 3 pipes.
  The load-bearing half — that no legitimate bind takes the nested form — holds exactly. Drive-by:
  `docker/validation/README.md` said 81 manifest rows / 38 true negatives against a real 84 / 42, and
  `runbook-sysmon18-remote-pipe.md` said "two things still need a host" while listing three.
  **What is not settled**: volume on a live host, in either direction. No legitimate *create* of
  either name appears anywhere in the corpus and none of the captures spans a boot, so the claim that
  a legitimate create would carry the bare name is inference. That half carries to #235, whose
  runbook gains it as item 4 with a pre-committed prediction and EfsPotato/RoguePotato rows in its
  firing table. Closes dotgibson/dotfiles-Defense#248.
  `Ledger: corpus 110 -> 111 rules, 128 -> 129 documents, techniques unchanged at 81. Privilege
  Escalation TA0004 9 | 14 -> 9 | 15, Stealth TA0005 3 | 5 -> 3 | 6, T1134.001 5 -> 6 rules. No new
  technique or tactic row, and no new Splunk precedence allowlist row.`

- **`\pipe\srvsvc` and `\pipe\epmapper` join the PipeEvent include list; EfsPotato and
  RoguePotato stop being unwatched on the mechanism plane.** Measured while gathering evidence for #240: every potato in the pinned
  `sbousseaden/EVTX-ATTACK-SAMPLES` corpus that stands up its own pipe uses the nested
  `\<something>\pipe\<endpoint>` shape, and two of the three do it on names nothing collected —
  EfsPotato on `\dd4c18dc-…\pipe\srvsvc`, RoguePotato on `\RoguePotato\pipe\epmapper`, both
  carrying their own `Image` on the create. `detections/sysmon/sysmonconfig-detection-lab.xml`
  dropped both events before Sigma ever saw them, which is the blocking constraint #240 records.
  The entries are deliberately `\pipe\srvsvc` and `\pipe\epmapper` rather than the bare names,
  and the measurement is the same shape twice: 7 of the 61 PipeEvent records match bare `srvsvc`
  and five are ordinary share enumeration (NetShareEnum, NetSessionEnum) arriving as `\srvsvc`
  from `Image=System`; 3 match bare `epmapper` and one is the legitimate endpoint mapper arriving
  as `\epmapper`. The narrow forms collect 2 apiece and leave the routine traffic out. Wanting
  that traffic is a separate decision and a separate rule.
  Worth recording on the `epmapper` side: that legitimate record is `Image=System`, not
  `svchost.exe`, so the `filter_legit: Image|endswith: '\svchost.exe'` #240 proposed would not
  have filtered it. Narrowing the collection is what does the job the Image filter was expected
  to do.
  **No rule reads either name yet**, which is the telemetry-ahead-of-detection hole #225 and
  #229 each closed one name at a time. Both are filed with the collection rather than after it,
  as dotgibson/dotfiles-Defense#248, and the config's comment block — which tracks which rule
  reads which name and why any name is unread — now distinguishes the two kinds of unread name:
  `lsarpc` because a rule there would be unfilterable volume and that is a decision,
  `\pipe\srvsvc` and `\pipe\epmapper` because the rule is owed. Closes
  dotgibson/dotfiles-Defense#240, whose three open questions carry to #248 — the volume one in
  particular, since no legitimate *create* of either name was observed and none of these captures
  spans a boot. `Ledger: unchanged — collection only, no rule, no tactic or technique count
  moves.`

- **A Sysmon-plane rule for the token swap itself, and the Stealth row widens a third time
  (follow-on to #239).** #239 established that Sysmon 1's `User` is the new process and
  `ParentUser` the creator, then used only the creator half to repair
  `potato_seimpersonate_sysmon_1`. `token_theft_parent_child_mismatch_sysmon_1.yml` (id
  `b7f135f0-c066-4b0b-ac45-3f6bb433be38`) uses both: a child running as SYSTEM whose creator
  was an app-pool / NETWORK SERVICE / LOCAL SERVICE identity. That is token theft stated as two
  fields on one event — a service identity cannot spawn SYSTEM without holding a token it did
  not start with — so unlike the potato pair it observes the outcome rather than the shape
  before it, and it takes the TA0005 half of T1134.001 on the reopen condition #223 wrote.
  `Stealth TA0005` goes `3 | 4` → `3 | 5`; the technique count, which is what measures the
  gap, does not move. It carries **no `Image` constraint** on purpose: measured against the
  four real potato captures in the pinned corpus it fires 4/4 where the potato pair fires 2/4,
  the difference being payloads (`notepad.exe`, `whoami.exe`) that no shell list catches, and
  the shell list removes no noise — its only matches across all 147 Sysmon-1 records swept are
  those four swaps. The tidier variant mirroring the 4688 rule's `filter_same_context` was
  rejected on evidence: it compiles to Splunk as `NOT ParentUser="*SYSTEM*"`, where `NOT` on an
  absent field matches, so on a pre-Sysmon-13 host it would fire on every SYSTEM process
  creation while the zircolite backend the gate runs stays silent — a defect the gate is
  structurally unable to see. Measurement in
  `docker/validation/labruns/2026-08-token-mismatch-sysmon-1.md`, including what it does not
  settle: `ParentUser` was still never observed on a real potato (all four captures predate
  Sysmon 13, so it was derived by `ProcessGuid` linkage), the corpus contains no EDR or RMM
  agent so the zero-false-positive result is "not yet met" rather than "does not occur", and
  the locale exposure is reasoned rather than measured.

- **The token-context half of T1134.001 closes, on a different event than #230 asked for
  (#230).** #223 reserved the Stealth half of T1134.001 for a rule that observes the
  impersonation rather than the shape around it, and named two candidates; #225 answered the
  spoolss one. The other candidate was "a token-context anomaly on 4624/4672", and it is
  declined on evidence: neither event is written by this attack. 4624 generates when a logon
  session is created and 4672 when privileges are assigned to a new one, and no live potato
  variant creates one — the pipe-impersonation majority never authenticates at all, the
  local-relay minority rides NTLM's local-call short circuit instead of calling
  `LsaLogonUser`, and `DuplicateTokenEx` preserves `AuthenticationId` so the resulting SYSTEM
  process reuses logon session 0x3e7. Only HotPotato and GhostPotato ever produced that
  shape, and both died with MS16-075 and CVE-2019-1384. Such a rule would have passed its own
  true positive and its own true negative and then sat inert, which is #149 with a Windows
  event id on it.
  What answers it is `detections/sigma/privilege_escalation/token_theft_process_target_subject_4688.yml`,
  on the plane where the telemetry exists. Event version 2 of 4688 carries a Target Subject
  block that Windows populates only when the creator and target "do not share the same
  logon", so a process whose Target Subject is SYSTEM was created with a token that is not
  its creator's — the theft stated as a field. It carries no `Image` constraint, so unlike
  the potato pair it survives a payload that is not a named shell; and because every variant
  ends in `CreateProcessWithTokenW` or `CreateProcessAsUserW`, it sits downstream of the
  DCOM-coerced variants that leave the spoolss rule silent. It takes both tactic tags on its
  own evidence. One assumption travels with it and is written into the rule rather than
  buried: whether the audit reads Creator Subject from the calling process's token or its
  impersonating thread token is inference from Microsoft's documentation, not a capture.
  Ledger: `Stealth TA0005 3 | 3 -> 3 | 4`, `Privilege Escalation TA0004 9 | 12 -> 9 | 13`,
  `T1134.001 3 -> 4 rules`. Tactic TECHNIQUE counts do not move, exactly as #230 predicted —
  the spoolss rule already took the row.

- **The rest of the Sysmon PipeEvent block gets read (#229).** #225 closed one of the five
  pipe names `detections/sysmon/sysmonconfig-detection-lab.xml` collects and left four
  collected-and-unread — the same telemetry-ahead-of-detection hole, one size smaller. Two
  rules close three of them:
  `svcctl_atsvc_remote_pipe_sysmon_18` (Sysmon 18 / ConnectPipe on `\svcctl` and `\atsvc`
  with `Image` = `System`) and `coercion_efsrpc_pipe_sysmon_18` (Sysmon 18 / ConnectPipe on
  `\efsrpc`).
  **This is corroboration, not new coverage, and the ledger should not be read as wider than
  it is.** The service smbexec/psexec installs over `svcctl` is already caught by
  `service_creation_psexec_7045`; the task atexec schedules over `atsvc` by
  `scheduled_task_suspicious_4698`; efsrpc coercion by `coercion_named_pipes_5145` and the
  Suricata `coercion.rules`. What the pair adds is a second, independent plane: the bind is
  visible on the host where those audit subcategories are never forwarded, and it is the
  request rather than the result, so it fires earlier in the chain. Only T1021.002 is a
  genuinely new technique row, and only because nothing here previously named the
  admin-share access itself.
  The invariant was re-derived, not copied. #225's shape was ownership on pipe *creation*,
  and it transfers to none of these: `svcctl`, `atsvc`, `efsrpc` and `lsarpc` are all created
  once at boot by the OS, and every tool in scope *connects* to a pipe already there — so the
  creation half detects nothing on those names and the new rules take the connect half, the
  opposite trade for the opposite reason. Origin replaces ownership: a remote SMB client's
  pipe open is serviced by the kernel SMB server, so `Image` reads `System` rather than a
  local `sc.exe`/`schtasks.exe`, and that is what separates impacket from administration.
  **`lsarpc` deliberately ships no rule.** Sysmon PipeEvent carries no authenticating
  principal, so `coercion_named_pipes_5145`'s `filter_machine` — the block that makes that
  pipe survivable on 5145 — has no counterpart here, and a coercion bind and a routine domain
  bind arrive as byte-identical events. The decline is argued in `DEFENSE-METHODOLOGY.md` and
  recorded in a form that runs: the efsrpc rule's true negative *is* an `lsarpc` bind. The
  cost is stated rather than buried — PetitPotam's default endpoint is `lsarpc`, so 5145
  stays the primary for coercion.
  Both rules ship with `unverified` fixture provenance on purpose. That Sysmon emits an 18
  for a remote SMB pipe open, attributed to `System`, is derived from where the kernel
  services that open rather than observed — the purple-team run that would confirm it has not
  been done, and until it has, the rules' silence means nothing.

- **`spoolss_pipe_impersonation_sysmon_17` — the one hole where the telemetry was already
  enabled and no rule consumed it (#225).** `detections/sysmon/sysmonconfig-detection-lab.xml`
  has collected Sysmon PipeEvent 17/18 on five pipe names since it was written, with a
  comment saying it exists to corroborate `potato_seimpersonate` — and no Sigma rule
  selected it. Both potato rules told the analyst to "confirm the SYSTEM outcome with
  Sysmon 17/18 on the spoolss/DCOM named pipe", which was an instruction to go read
  telemetry the corpus collected and had no detection for. The ingestion was done ahead of
  the detection and the detection never followed.
  The new rule closes that. Its invariant is ownership rather than content: legitimate
  `spoolss` pipes are created by the print spooler, and PrintSpoofer-class tools stand up
  their *own* pipe and coerce the spooler into connecting to it, so a non-spooler process
  creating one is the anomaly. That is a shape, not an IOC — it survives renaming the
  binary. It is pinned to `EventType: CreatePipe` deliberately: `category: pipe_created`
  resolves to 17 *and* 18, but the only connect the attack generates is the spooler binding
  back, which the rule's own `spoolsv.exe` filter removes — so everything surviving the
  filter on 18 would be ordinary print traffic. Signal on 17, noise on 18.
- **This reverses the standing decision in #223/#224, on the terms that decision set.** Those
  issues declined the TA0005 (Stealth) half of T1134.001 for the `potato_seimpersonate` pair
  because what the pair selects is a service identity spawning a shell — the shape *before*
  the token is stolen — and recorded a reopen condition: a rule that actually detects the
  impersonation "earns the TA0005 half on its own evidence, and should take it". This is
  that rule, and it takes both tactic tags. The pair still declines, and
  `DEFENSE-METHODOLOGY.md` now records the argument as settled rather than pending; the
  4624/4672 token-context half of the reopen condition remains open. Ledger:
  `Stealth TA0005 2 | 2 -> 3 | 3`, `Privilege Escalation TA0004 9 | 11 -> 9 | 12`.

- **`htpx-drift.yml` — a weekly question about the pinned corpus, and a correction to what
  #202 claimed.** Pinning htpx (`detections/htpx.pin`) is what makes `check-htpx-pairing.sh`
  reproducible, and it opens one specific hole: **the gate reads the pinned sha, but the
  `references:` URLs the rules write point at `/blob/main/`.** So if upstream removes or
  renames an entry this repo names, the link is a live 404 for anyone who clicks it while CI
  stays green. Nothing watched for that. This does, weekly, and the report leads with exactly
  those entries.

  **The correction.** #202's commit message and PR said `bloodhound-sharphound` "was renamed
  `bloodhound-collect` upstream". That is wrong, and the distinction matters. Checked against
  htpx's full history: `bloodhound-sharphound`, `bloodhound-sharphound-4662`,
  `archive-staging-rar`, `local-data-collection` and `rogue-account` have **never existed** in
  that repo — not as a file, not as an `id:`, in any commit. All eight dead references were
  ids written *here* that were never right, not upstream drift. The fix was the same either
  way, and `check-htpx-pairing.sh` catches that class permanently at author time. But the
  rename story would have made this workflow look like a response to something that had
  already happened, when the hole it covers has not bitten yet. It is a cheap weekly question,
  not a reaction.

  **It reports on corpus changes, not commits.** A pin behind by a README edit or a
  `.gitignore` commit is behind by nothing — only two gates read this corpus and both read
  `entries/` alone. Verified against real history: two consecutive upstream commits that
  touched no entry produce no issue. Filing for those is the nagging `core-drift.yml`'s header
  says it refuses to do, and a weekly nag becomes a weekly ignored issue.

  Report-only, like `core-drift.yml`: one deduplicated issue via the existing
  `file-routine-issue.sh`, nothing changed. Bumping the pin stays deliberate, because a bump
  moves `HTPX-COVERAGE.md` and that diff is the point.

  `check-htpx-pairing.sh` gained `--list-claims`, a data query printing every entry this repo
  names. The workflow uses it rather than re-implementing "what counts as a claim" in YAML —
  that definition already has two readers, and a third would be how they start disagreeing.

- **The Defense↔htpx link is checked, not just asserted — `check-htpx-pairing.sh` plus a
  drift-gated `HTPX-COVERAGE.md`.** `detections/README.md` opens by promising that each
  rule names the exact Offense fold and **htpx pair** that reproduces it, "so the purple
  loop is closed in the file itself". Rules kept that promise in three places — ~84
  `references:` URLs, an `htpx pair <id>` in each validation note, and 82 cells of the
  `Validate with (Offense fold · htpx pair)` tables — and **nothing verified any of it**.
  htpx is a separate repo on its own release cycle, so an entry renamed there left a rule
  here pointing at a 404, and the only way to find out was for someone to click the link.

  The split is the design decision #196 asked for, and it is deliberate:

  - **Claims are a hard gate.** Naming an entry is a factual assertion about another
    repo — it is true or it is false. `check-htpx-pairing.sh` resolves every named entry
    against the pinned corpus and checks the blue ones still pair back to a red entry
    that points at them.
  - **Gaps are a report.** `HTPX-COVERAGE.md` renders which blue entries this repo
    claims, which it does not, which techniques here the corpus has no attack for, and
    which entries htpx declares unpaired. It never fails on a gap and it is drift-gated,
    so a change in the shape of the boundary arrives as a reviewable diff. htpx spans
    Okta, Workspace, GitHub Actions, GitLab, Jenkins, Harbor, Vault, Terraform Cloud,
    Snowflake, Cloudflare, npm and PyPI; a bidirectional foreign key would be red forever
    and silenced within a week. The issue predicted exactly that.

  **Declared holes are excluded by field, not by an allowlist.** htpx now requires
  `pair_note:` on any entry carrying `pair: null`
  ([htpx#98](https://github.com/dotgibson/htpx/pull/98)), so the report reads the upstream
  reason verbatim instead of keeping a local copy of someone else's decision — which is
  the thing that goes stale.

  **The corpus comes from a pinned commit** (`detections/htpx.pin`), fetched by
  `htpx-corpus.sh`. Same argument as `attack-data.pin`: a check whose answer depends on
  what upstream did this morning is not a gate. No `sha256` field, because the pin names a
  git commit and git's own object hashing already binds it — verifying HEAD against the
  pin *is* the digest check. This repo deliberately does not vendor htpx as a subtree the
  way Offense does; two gates read it, and a ~200-file subtree plus a second sync
  obligation is a steep price for that.

  **Adopted after fixing what it found, in the same PR** — the standard
  `check-rule-coverage` and the Splunk precedence gate were held to. Eight dead names:

  - `bloodhound-sharphound` / `bloodhound-sharphound-4662` were renamed
    `bloodhound-collect` upstream — a dead `references:` URL, a dead validation note, and
    a dead table cell.
  - `archive-staging-rar`, `local-data-collection` and `rogue-account` named entries htpx
    has **never had** — the corpus's Collection and Exfiltration entries are all SaaS-side
    and it has no account-creation entry at all. Those rules now say so in prose rather
    than naming a phantom, which reads as a working cross-reference.

  Half of those were in the README table, which is why the gate reads that column too and
  not just the rules.

- **`host_enum_srvsvc_wkssvc_5145` now cites its htpx blue entry.** The rule's validation
  note has named the red side (`smb-enum-nxc`) since it was written, but the corpus had no
  detection to put beside it —
  [htpx#97](https://github.com/dotgibson/htpx/issues/97) tracked that hole for exactly this
  rule. `entries/blue/smb-enum-5145.md` is now upstream, ported from this rule, and the
  rule references it. It is the first edge the new gate was built to verify, so the gate
  ships with a live cross-boundary link rather than an empty set.

- **The repo hygiene surface: `Makefile`, `CONTRIBUTING.md`, `.editorconfig`,
  `.gitattributes`, and the PR/issue templates.** This repo and `dotfiles-Offense` are
  deliberate mirrors — equal CI weight at 14 workflows each, and Defense carries *more*
  tracked files — but Defense was the only repo in the fleet missing all of these at
  once.

  The `Makefile` is the one with immediate value: every gate here was already real and
  already scripted, but there was no front door, so reproducing CI locally meant reading
  `.github/workflows/` and reconstructing the command list by hand. It wires what
  exists — `tests/lint-shell.sh`, `tests/test-defense.sh`, the four `--check` drift
  gates, the methodology and validation-coverage gates, `lab-smoke.sh` — and reads
  `MARKDOWNLINT_VERSION` from the vendored Core pins so a local run matches CI exactly.

  **Offense's target list was not ported wholesale**, because that would have recreated
  in reverse the exact bug Offense's Makefile was written to fix: `core-sync`,
  `core-lock` and the `companion-*` targets name scripts this repo does not have (Core
  is pushed *into* here by `dotfiles-core`'s own `make sync`, and this repo vendors no
  htpx companion). They are absent rather than stubbed.

  `.gitattributes` is the one with teeth. `dotfiles-Arch/CLAUDE.md` documents what its
  absence costs when a repo is touched from Windows over a UNC share: a `.sh` that
  picks up CRLF gets a shebang of `…/env bash\r` and dies with *"bad interpreter"* —
  text that looks perfectly valid and that both `shellcheck` and `bash -n` accept. It
  also pins `*.rules`, `*.zeek` and `*.pcap`, which are this repo's product and are
  parsed by tools that are not uniformly CRLF-tolerant.

  Adding this file also makes Defense visible to `dotfiles-web`'s changelog feed, which
  derives from each repo's `CHANGELOG.md` and had been skipping this one for want of the
  file. (dotgibson/dotfiles-Defense#196)
