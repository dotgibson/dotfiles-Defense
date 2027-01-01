# Defense Methodology — the detection map behind the tool layer

The "why" for `defense/defense.zsh`, `detections/`, and `docker/`: how the blue
tooling lines up against MITRE ATT&CK from the defender's seat. Mirror of Offense's
`OFFENSIVE-METHODOLOGY.md` — same ATT&CK through-line, opposite chair.

> The validation half lives across the fence: Offense's `PURPLE-TEAM.md` pairs each
> attack with the detection it trips. Detection engineering here + attack-paired
> detections there = the full purple loop.

## The philosophy

- **Detect the invariant, not the IOC.** Climb the Pyramid of Pain — spend
  detection budget on behaviors the technique cannot avoid (Kerberoast RC4
  downgrade, DCSync replication right, relay host-mismatch), not brittle IOCs.
- **A detection isn't real until it's fired on purpose.** Write the rule, make
  the attack happen (Atomic Red Team, Caldera, or your Kali box), watch it
  trigger. Untested detections are hypotheses.
- **No data source, no detection.** Coverage is an ingestion problem first. Map
  what you collect to what you want to catch; the gaps are the roadmap.
- **Tune for signal.** A noisy rule gets muted, and a muted rule is a blind spot.
- **Evidence is handled, not hoarded.** Case data lives outside the repo, with a
  timeline and provenance.

## ATT&CK tactic → data source → detection

| ATT&CK tactic            | Primary data sources                                                                                      | Where detections live | Validate with (Offense)                                                                  |
| ------------------------ | --------------------------------------------------------------------------------------------------------- | --------------------- | ---------------------------------------------------------------------------------------- |
| Initial Access           | npm / PyPI publish audit logs                                                                             | sigma                 | htpx pairs `npm-malicious-publish` / `pypi-malicious-publish`                            |
| Recon / Discovery        | 4688/4104, 4798/4799, 5145, 1644/4662, 4648                                                               | sigma                 | recon / AD-enumeration folds (no network-plane recon detection yet)                      |
| Credential Access        | Sysmon 10, 4625/4768/4769/4771, 4662, 5145, Zeek Kerberos                                                 | sigma, network        | Kerberoast / DCSync / LSASS folds (Responder capture: no detection yet)                  |
| Lateral Movement         | 4624 type 3, 4688/Sysmon 1, 7045                                                                          | sigma                 | lateral-movement fold                                                                    |
| Priv Esc / Persistence   | Sysmon 1/13/17, 4720/7045                                                                                 | sysmon, sigma         | persistence / privesc folds; LOLBAS → `detections/sigma/stealth/`                        |
| Coercion / Relay / AD CS | 5145 pipes, 4886/4887 requests (SAN compared at triage), 4624 relay mismatch, 4768 PKINIT as a DC account | sigma, siem           | coercion → relay → DC fold                                                               |
| Collection               | 4663 file reads, 4688 archive cmds                                                                        | sigma                 | collection / exfil fold                                                                  |
| Exfil / C2               | Suricata, Zeek conn/dns/ssl, CloudTrail share grants, Sysmon 17/18 pipes                                  | network, sigma        | reverse-shell / pivot folds; htpx pairs `aws-snapshot-share-exfil`, `adaptix-smb-beacon` |
| Impact                   | 4688 destructive + service-stop cmds, 4663 file writes, Zeek conn                                         | sigma, network        | ransomware chain (teardown → recovery → payload); cryptomining pair                      |
| Anti-forensics           | 1102 + 104 log clears, auditd history syscalls, 4742 rogue DC                                             | sigma                 | DCShadow fold; `wevtutil cl` / `shred ~/.bash_history` on a lab host                     |

The right-hand column is the point: every row has a Offense fold that proves the
detection works.

**Initial Access is the newest row, and it exists because the tag was wrong, not because
the detection was missing.** Its two rules — `detections/sigma/npm/npm_malicious_package_publish.yml`
and `detections/sigma/pypi/pypi_token_release_upload.yml` — have covered T1195.002
(Compromise Software Supply Chain) since they were written, but tagged `attack.execution`.
T1195.002 is Initial-Access-only in ATT&CK, so the tactic column read zero in
`detections/navigator/COVERAGE.md` while Execution over-counted it, and this table had no row at
all. The weekly `/coverage-gap` routine caught it in #209.

The row is narrow on purpose: it is the *registry* plane, not the endpoint. Both rules
fire on a publish event in an npm or PyPI audit log — a package shipped by an actor that
is not the sanctioned CI identity, or a release uploaded with a long-lived token rather
than OIDC trusted publishing. The downstream execution their descriptions mention (the
trojanized version that every `npm install` then runs) is the *consequence*, which is why
it is prose and not a second tactic tag.

**The Anti-forensics row spans two ATT&CK tactics, and reading it needs one fact about
v19 that is easy to get wrong.** ATT&CK v19 split Defense Evasion into **Stealth
(TA0005)** and **Defense Impairment (TA0112)**, and the split did not fall where the
names suggest. Log *clearing* went to **Defense Impairment**, not Stealth: the old
*Clear Windows Event Logs* sub-technique was revoked and re-issued as **T1685.005**
under TA0112, and *Clear Linux or Mac System Logs* went the same way. (Their pre-v19
ids are deliberately not written here — a revoked id in this file reads as a coverage
claim to `detections/check-methodology.sh`, and `detections/check-attack-tags.sh` is
the gate that pins the current numbering.) So
`detections/sigma/defense_impairment/windows_event_log_cleared_1102.yml` and its
per-channel sibling
`detections/sigma/defense_impairment/windows_event_log_cleared_104.yml` (both
**T1685.005**) count toward Defense Impairment, and only
`detections/sigma/linux/history_clearing.yml` (**T1070.003** Clear Command History,
which v19 left where it was) counts toward Stealth.

Two rules for one technique is not double-counting: 1102 is written only for the
Security channel and 104 only for everything else, they therefore sit on different
logsources (`service: security` vs `service: system`), and Sigma allows one logsource
per rule. Deploy both — clearing Sysmon's operational channel and leaving Security alone
is a real evasion, and it is 104 that catches it. The same forced split is why
`detections/sigma/privilege_escalation/` carries a `potato_seimpersonate_*` pair.

This is written down because #215 was filed on the opposite assumption — that authoring
the Windows log-clearing rule would fill the thin `Stealth` row in
`detections/navigator/COVERAGE.md`. It does not, and tagging it `attack.stealth` to make
it would fail the pairing assertion in `detections/check-attack-tags.sh`. Nor could the
gap be ledgered instead: T1070 is already covered by
`detections/sigma/registry/harbor_artifact_deleted.yml`, so listing it in the
`known-absent` marker fails `detections/check-methodology.sh` in the other direction.
Both rules were written; they land in different rows, and that is correct rather than a
mistag.

Stealth is seven techniques and eight rules, and that is an honest reading of the corpus
rather than an artifact of tagging. Two of the techniques — T1070 and T1070.003 — are the
command-history and artifact-removal work described above, one rule each. Three more —
T1218.005, T1218.010 and T1218.011 — arrived together in #352 on one rule,
`detections/sigma/stealth/lolbin_proxy_execution_suspicious_target.yml`, the first in that
directory: mshta, regsvr32 and rundll32 proxying attacker-supplied code, keyed on the
*target* (a URL or scriptlet, a UNC path, a user-writable directory) rather than on the
binary, the way #351 gated the 4698 LOLBin arm. The sixth is T1134.001, and it arrived by
the route this section reserved for it rather than by a tag: see below. It now carries four
rules, added one at a time and each on its own evidence —
`spoolss_pipe_impersonation_sysmon_17` (#225) on the mechanism,
`token_theft_process_target_subject_4688` (#230) on the token's provenance,
`token_theft_parent_child_mismatch_sysmon_1` (#239 follow-on) on the same outcome read from
the other channel, and `srvsvc_epmapper_pipe_impersonation_sysmon_17` (#248) on the same
mechanism as the first, for the two endpoints it cannot see. The seventh is T1127.001,
MSBuild, and it arrived the way #352's three did — by target, not by binary:
`detections/sigma/stealth/msbuild_inline_task_execution.yml` (#367) fires when MSBuild is
pointed at an inline-task project staged where a project never lives (a URL, a UNC path,
`\Users\Public\` or `\ProgramData\`) or loading a custom `/logger:` assembly from a temp
dir, keyed on the target the same way the lolbin rule is, and deliberately omitting a bare
`\Users\` arm because a developer's own source tree lives there. The rest of TA0005 is
masquerading, obfuscation, process injection and the other proxy-execution binaries
(msiexec, CMSTP, InstallUtil/Regasm, hh.exe — each needs its own target gating) — a body of
work this repo has only begun, not one it has misfiled.
**The technique count is the one that measures the gap.** It sat at three from #225
through #248 while T1134.001 went from one rule to four: four rules on one technique is
depth, not breadth, and that row widening was one technique being covered from three
planes — mechanism, token provenance, outcome — rather than TA0005 getting less thin. #352
is the first time the count moved, three to six, and it moved by breadth — three techniques
nothing here had touched, on one rule — which is the reading this paragraph exists to protect.
It moved once more in #367, six to seven, the same way: MSBuild (T1127.001), one technique
and one rule, the first of the proxy-execution binaries named above to be started.

**The pair still declines the row, and #223 is still the reason.** Because T1134.001 is
dual-tactic, `detections/sigma/privilege_escalation/potato_seimpersonate_4688.yml` and its
Sysmon-1 twin could legally claim the TA0005 half — the pairing assertion in
`detections/check-attack-tags.sh` asserts a tactic tag is *earned* by some technique
tagged beside it, not that every tactic is claimed, so the tag would pass and
`detections/navigator/COVERAGE.md` would read `Stealth TA0005 | 7 | 10` instead of the
`7 | 8` it reads today. The pair does **not** claim it. What those rules select is a service identity
spawning a shell — the shape *before* the token is stolen, keyed on the un-masked
account field — and their own descriptions concede they cannot show the run-as-SYSTEM
result. The evasion is the part they cannot see. Taking the row would buy two rules'
worth of apparent TA0005 coverage backed by no detection of evasion, and `/coverage-gap`
is told to trust `COVERAGE.md` rather than recompute it, so the cost lands on the next
person ranking holes. The precedent runs the same way —
`detections/sigma/lateral_movement/unconstrained_delegation_4624.yml` claims a deliberate
subset of its three techniques' tactics and says so above the block.

**Reopened and answered by #225.** This section used to end on a condition: *a rule that
actually detects the impersonation — Sysmon 17/18 on the spoolss/DCOM named pipe, or a
token-context anomaly on 4624/4672 — earns the TA0005 half on its own evidence, and
should take it.* The spoolss half of that condition is now met by
`detections/sigma/privilege_escalation/spoolss_pipe_impersonation_sysmon_17.yml`, which
takes both tactic tags. PrintSpoofer-class tools do not abuse the spooler's own pipe;
they stand up their own and coerce the spooler into connecting to it, so a non-spooler
process *creating* a pipe named `spoolss` is the impersonation becoming visible. That is
evidence of the evasion, not of the shape around it, which is what the tag was being
reserved for. Note the rule pins itself to pipe **creation**: `category: pipe_created`
resolves to Sysmon 17 and 18, and on a connect event the only thing the attack produces
is the spooler binding back — which the rule's own `spoolsv.exe` filter removes — so
everything that would survive the filter there is ordinary print traffic.

**The token-context half is closed by #230, and not where #230 expected.** That half asked
for a rule reading 4624/4672 for an anomalous token context. There is no such rule, because
those two events are not written by this attack. 4624 generates when a logon SESSION is
created and 4672 when privileges are assigned to a new one, and no potato variant creates a
session: the pipe-impersonation majority never authenticates at all — `ImpersonateNamedPipeClient`
is a kernel token attachment, not a protocol — and the local-relay minority (Rotten, Juicy,
LocalPotato) rides NTLM's local-call short circuit, which hands the caller's existing token
to the server context in place of calling `LsaLogonUser`. `DuplicateTokenEx` then preserves
`AuthenticationId`, so the SYSTEM process the operator ends up with sits in logon session
0x3e7 rather than a fresh one. The only variants that ever produced the shape #230 imagined
are HotPotato and GhostPotato, dead since MS16-075 and CVE-2019-1384 respectively. A rule
built on it would have passed its own true positive AND its own true negative and then sat
inert in production, which is #149 with a Windows event id on it. Recorded here rather than
left as a silence, because the next person to read the reopen condition would otherwise
re-derive it.

**What answers it instead is 4688, and the tag moves there.**
`detections/sigma/privilege_escalation/token_theft_process_target_subject_4688.yml` takes the
TA0005 half on the plane where the telemetry exists. Event version 2 of 4688 (Windows 10 and
Server 2016 onward) added a Target Subject block, populated — in Microsoft's own words — only
when the creator and target "do not share the same logon". A process whose Target Subject is
SYSTEM was therefore created with a token that is not its creator's, which is the theft
stated as a field rather than inferred from the shape around it. It is also the property #230
actually wanted: every variant ends in `CreateProcessWithTokenW` or `CreateProcessAsUserW`, so
this sits downstream of all of them, including the ones that coerce over an endpoint other
than `spoolss` and so leave the pipe rule silent. One caveat travels with it and is written
into the rule: whether the audit reads Creator Subject from the calling process's token or
from its impersonating thread token is inference from Microsoft's documentation, not a
capture, and a lab run settles it — the same run that would establish whether the potato pair
has ever fired on a real potato.

**Half of that run has now happened, and the potato pair had not been firing (#239).** The
question was narrower than the 4688 caveat above and was answered without a host, by the #165
route the Sysmon-18 premise took: go to the published capture and see what it settles. It
settles this one completely. `potato_seimpersonate_sysmon_1.yml` keyed on Sysmon 1's `User`,
in the belief that it named the account that created the process the way Security-4688's
`SubjectUserName` does. It does not — `User` is the **new process's** account, which the
captures show plainly wherever a provably-SYSTEM creator produces a non-SYSTEM child
(`winlogon.exe` → `userinit.exe` running as the logging-on user — 78 such records across three
hosts, GUID-linked to their parents, out of 1491 Sysmon-1 records swept from all 278 EVTX). The consequence is the bad kind of wrong: on an ordinary service-spawns-shell
event the creator and the child are the same account, so the rule looked right and its fixture
passed; on a successful potato they diverge, which is what the technique *is*. Run against
six real potato captures on four hosts — RogueWinRM, NetworkServiceExploit, RottenPotato from
an IIS webshell, EfsPotato, RoguePotato and PrintSpoofer — the shipped rule fired on **none**
of them. What it had been
quietly detecting all along is the webshell foothold before the swap, which is worth having
and is not what `detections/README.md` or `detections/navigator/COVERAGE.md` said it was. The
fix is `ParentUser`, which is `SubjectUserName`'s actual counterpart, and the corrected rule
fires on the two captures whose payload is a named shell; the other four spawn `notepad.exe`,
`whoami.exe` and `nc64.exe`, or were run by an already-interactive admin, and are missed for the separate, already-documented reason that the pair
carries an `Image` shell list at all. Written up in
`docker/validation/labruns/2026-08-potato-sysmon1-user-semantics.md`.

Two things the same run answered that nobody had asked. The reading does not depend on
Sysmon-internal inference at all: one sample in the corpus carries **both** a Sysmon 1 and a
Security 4688 for the same process creation, and there Sysmon's `User` matches 4688's *Target*
while its `LogonId` matches `TargetLogonId` rather than `SubjectLogonId` — a numeric identifier
carried independently by two providers, so it cannot be read as a spelling difference between
them. And the parenting question a `ParentUser` rule quietly depends on is measured rather than
assumed: `CreateProcessWithTokenW` is serviced by the Secondary Logon service in `svchost.exe`,
so had seclogon created the payload rather than the tool, `ParentUser` would read SYSTEM and the
corrected rule would be inert. On all six captures the escalated process's parent is the tool
itself, with no reparenting — which also rules out the seclogon route to the Creator Subject
caveat above, leaving only the thread-token route that caveat actually states.

The Security channel yielded something too, though nothing about a potato:
`token_theft_process_target_subject_4688.yml` **fired on real telemetry** for the first time, on
a genuine token swap; its fixtures' event-version-2 key set proved identical to six captured
4688s; its pre-Windows-10 falsepositives note is now measured, on captured event-version-1
records that carry no Target Subject block at all; and one captured 4688 populates
`TargetUserName`/`TargetDomainName`/`TargetLogonId` while `TargetUserSid` reads the null SID,
which matters because `TargetUserSid` is the only one of the four that rule can see.

Three things that record keeps honest. `ParentUser` was **never observed on a potato** — all
six captures predate Sysmon 13, which introduced the field, so the firing run derived it by
linking each record to its parent's own Sysmon-1 record on `ProcessGuid`; the corrected rule is
proven to name the right field, not to have fired on an untouched captured event. The Sysmon 13+
requirement is a real ingestion constraint and is now stated in the rule rather than assumed,
because on an older build the selection is silently unsatisfiable rather than noisy — the same
failure mode one layer down. And **none of this touches the potato 4688**: no 4688 from a potato
exists in the corpus, so `potato_seimpersonate_4688.yml` is still unconfirmed on a real one, and
the thread-token half of the Creator Subject caveat above is exactly as open as it was. *Reopen
when* a host exists: `docker/validation/labruns/runbook-potato-seimpersonate.md` is the runbook,
and dotgibson/dotfiles-Defense#246 is the tracker #239 was split into for it.

**The Sysmon plane gets its own reading of the outcome, and the Stealth row widens a third
time.** #239 corrected the potato pair to key on `ParentUser` and stopped there, because the
other shape the same measurement unlocked — the child being SYSTEM while the creator is a
service identity — is a new detection rather than a correction. It is now
`detections/sigma/privilege_escalation/token_theft_parent_child_mismatch_sysmon_1.yml`, and it
takes both tactic tags. The argument for the TA0005 half is the one #223 wrote the reopen
condition for: a process running as a service identity cannot cause a child to run as SYSTEM
without holding a token it did not start with — `CreateProcessWithTokenW` needs SeImpersonate
plus a token, `CreateProcessAsUserW` needs SeAssignPrimaryToken plus a token, and there is no
third door — so the rule selects the theft's result rather than the shape around it. That is
what the potato pair cannot do and says so. Measured on the #239 captures: 5 of the 6 real
potatoes in the corpus, against the pair's 2, and no other match in 1491 Sysmon-1 records. The
three extra are the ones whose payload is `notepad.exe`, `whoami.exe` and `nc64.exe`, which is
why the rule carries no `Image` constraint —
`docker/validation/labruns/2026-08-token-mismatch-sysmon-1.md` records that the shell list
would cut the detections from five to two and remove no noise. The sixth potato is out of
reach of both rules for a different reason: PrintSpoofer's operator was already an interactive
admin, so no service identity appears on that event at all.

Two things that rule is careful about, both worth keeping. It is **weaker than its 4688
sibling and says so**: Windows populates Target Subject itself, where this rule infers the
mismatch by comparing two fields, and 4688 keys on the SID `S-1-5-18` where Sysmon 1 carries no
SID at all and must match the string `SYSTEM`, which localisation can move. Prefer the 4688
rule where you collect 4688. But they are not redundant, because the open #238 question —
whether Creator Subject is read from the calling process's token or its impersonating thread
token — is an exposure of the 4688 rule alone; `ParentUser` comes from the parent *process's*
token, so this rule stands exactly where that one might fall. And the **more elegant form was
rejected on measurement**, not taste: mirroring the 4688 rule's `filter_same_context` structure
(`User` is SYSTEM and NOT `ParentUser` is SYSTEM) finds the same four and nothing more here,
but it compiles to Splunk as `NOT ParentUser="*SYSTEM*"`, and Splunk's `NOT` matches an absent
field. On a pre-Sysmon-13 host, which emits no `ParentUser`, that form fires on every SYSTEM
process creation while the zircolite/SQLite backend the gate runs stays silent on the same
rule and events. The gate cannot see that class of defect because the gate runs the quiet
backend — #149 wearing a new face, and the reason the shipped rule states its selection
positively.

Two shapes were considered on the way and rejected, so they are not re-proposed. A flat 4672
selection is noise by construction — every SYSTEM logon on the host emits one, at service
start rather than at escalation. And a 4624-to-4672 session join cannot be built here even if
the events existed: 4624 carries the session in `TargetLogonId` and 4672 in `SubjectLogonId`,
Sigma's only mechanism for reconciling that is `aliases`, and the SQLite backend zircolite
runs templates aliases into the WHERE clause, so the rule would compile to Splunk and never
fire under the validation gate. Grouping on `Computer` instead degrades to "some 4624 and some
4672 happened on this host", which is worse than the flat rule already rejected. The narrow
reopen condition that remains is a variant obtaining its token through `LsaLogonUser` rather
than duplication — JuicyPotatoNG is the live candidate, and its tell would be a 4624 LogonType
9, not a 4672.

**The rest of the PipeEvent block, and the names that stay unread (#229).** #225 left
four of the then-five collected pipe names consumed by nothing, which is the same
telemetry-ahead-of-detection hole it had just closed, one size smaller. Two rules close
three of them: `detections/sigma/lateral_movement/svcctl_atsvc_remote_pipe_sysmon_18.yml`
on `atsvc`/`svcctl`, and
`detections/sigma/credential_access/coercion_efsrpc_pipe_sysmon_18.yml` on `efsrpc`.
Neither widens coverage, and the ledger should not be read as though they do: T1569.002 is
already held by `service_creation_psexec_7045`, T1053.005 by
`scheduled_task_suspicious_4698`, and T1187 by `coercion_named_pipes_5145` together with
`detections/network/suricata/coercion.rules`. What the pair buys is a second, independent
plane — the bind is visible on the host, so it survives an estate that forwards neither
7045 nor 4698 nor 5145, and it is the *request* rather than the result, so it is earlier in
the chain. The one genuinely new technique row is T1021.002, and it is new only because
nothing here previously named the admin-share access itself.

The invariant had to be re-derived rather than copied across, and that is the part worth
recording. #225's shape was ownership on pipe **creation** — the spooler is the only
legitimate creator of a `spoolss` pipe, so any other creator is anomalous on its own. It
transfers to none of the other four. `svcctl` is created once at boot by `services.exe`,
`atsvc` by the Task Scheduler, `efsrpc` and `lsarpc` by `lsass.exe`, and every tool in scope
**connects** to a pipe that is already there — impacket-psexec creates pipes of its own, but
they are `RemCom_*` names the baseline does not collect. The creation half therefore detects
nothing on these names, and the new rules take the connect half: the opposite trade to #225,
for the opposite reason. What replaces ownership is *origin*. A remote SMB client's pipe open
is serviced by the kernel SMB server, so `Image` reads `System` rather than the local
`sc.exe` or `schtasks.exe` that would otherwise be binding, and "this came from off-box" is
what separates impacket from ordinary remote administration. The efsrpc rule does not need
even that much and is deliberately not keyed on `Image`: over SMB that pipe is bound by
almost nothing but MS-EFSR and the tools that abuse it.

**Two more names were added, and #248 gave them their rule.** The include list carries
`\pipe\srvsvc` and `\pipe\epmapper`, read by
`detections/sigma/privilege_escalation/srvsvc_epmapper_pipe_impersonation_sysmon_17.yml`. Every
potato in the pinned EVTX corpus that stands up its own pipe uses the nested
`\<something>\pipe\<endpoint>` shape, and two of the three do it on names nothing collected:
EfsPotato on `\<guid>\pipe\srvsvc`, RoguePotato on `\RoguePotato\pipe\epmapper`. Both were
therefore unwatched on the mechanism plane — the same ownership-on-creation shape #225 used for
`spoolss`, on names the agent dropped before Sigma could see them. That was #240 for RoguePotato,
closed by collecting the name; #248 is the rule, filed *with* the collection rather than after it
so the block never acquired an unconsumed name without a tracker attached. Unlike `lsarpc` below,
these two were never unread on principle — only unwritten.

The three questions #240 left open were re-derived rather than inherited, and the record is
`docker/validation/labruns/2026-08-srvsvc-epmapper-pipe-creation.md`, which re-ran the sweep from
scratch because the original figures lived only in a config comment. Over the pinned corpus's 61
PipeEvent records:

- **Creation, not connection**, and for a third distinct reason — neither #225's nor #229's.
  Every nested pipe in the corpus produces exactly one 17 and one 18, tens of milliseconds apart.
  The 17 carries the *tool's* `Image`; the 18 is the coerced service binding back as
  `Image=System`, `ProcessId=4`, naming the victim. Dropping the `EventType` pin takes the rule
  from 2 matches to 4 and adds no attack it did not already see, only a misattributed second copy
  of each. The pin buys deduplication and attribution and costs no coverage. Contrast
  `coercion_efsrpc_pipe_sysmon_18`, where the pin is load-bearing against *noise* because lsass
  creates `\efsrpc` every boot — a hazard that does not exist here, since the legitimate creates
  are of the bare names and the rule does not select those.
- **One rule, not two.** The two names share every column that decides a split: the same
  invariant, the same `EventType` pin, no `Image` key, the same technique and both its tactics,
  the same (empty) false-positive story. That is the `svcctl`/`atsvc` case, not the `efsrpc` one,
  where the split existed because the invariant genuinely differed.
- **The generic `\<x>\pipe\<y>` shape was rejected**, and the decisive objection is measured
  rather than argued. On the create half it matches 3 of 61 and all three are attacks — but the
  third is PrintSpoofer's nested `spoolss` pipe, which `spoolss_pipe_impersonation_sysmon_17`
  already fires on, so its marginal coverage over this corpus is **zero**. Two further objections
  stand alone: it needs *unfiltered* PipeEvent collection, so on a host running this baseline it
  would see only the seven collected names and buy nothing — a much larger ingestion decision than
  a rule may make on the config's behalf — and 3-of-3 is drawn from a corpus that is overwhelmingly
  attack telemetry, so it says nothing about how often a working desktop creates a nested pipe.
  It also still misses GodPotato, which hooks `combase`'s RPC dispatch table and can name its pipe
  anything. *Reopen when* PipeEvent collection is widened past an include list — at which point the
  generic form should **replace** that rule rather than sit beside it, and its own volume must be
  measured first.

Two things about the entries themselves are deliberate. They are `\pipe\srvsvc` and
`\pipe\epmapper`, not the bare names: of the 61 records, 7 match `srvsvc` and 3 match `epmapper`,
and the six benign ones are all EventID 18 binds — five bare `\srvsvc` (four from `Image=System`,
one from `wmiprvse.exe`) across share enumeration, session enumeration and remote named-pipe
discovery, plus the one legitimate bare `\epmapper`. None takes the nested form, so the narrow
entries collect 2 apiece and leave the routine traffic out; wanting that traffic is a different
rule and a different decision. And the legitimate `\epmapper` record is `Image=System`, not
`svchost.exe`, so the `filter_legit` #240 proposed would not have filtered it — narrowing the
collection is what actually does, which is why the rule ships with no `filter_*` block at all.

What is **not** settled is volume on a live host. No legitimate *create* of either name appears
anywhere in the corpus, which is consistent with once-per-boot creation by the Server service and
`rpcss` but is absence of evidence — none of these captures spans a boot, and 61 records from an
attack-sample collection are not a baseline. #248 closes on the rule; that question carries
to #235, alongside the `lsarpc` volume count below.

**`lsarpc` ships no rule, and that is a decision rather than an omission.** It stays
collected as hunt and pivot material. Sysmon PipeEvent carries no authenticating principal —
`User` is the local process's identity, not the account on the far end of the SMB session —
so `coercion_named_pipes_5145`'s `filter_machine`, the one block that keeps that pipe
survivable there, has no counterpart on this plane. A DFSCoerce bind and a domain member's
routine `lsarpc` bind arrive as byte-identical events, and a rule over them would be
unfilterable volume: a noisy rule gets muted, and a muted rule is a blind spot with extra
steps. The cost of declining is stated rather than buried — PetitPotam's *default* endpoint
is `lsarpc`, so the new `efsrpc` rule does not see the default invocation, and 5145 remains
the primary for coercion. This is the same "prefer the efsrpc/spoolss subset" trade
`coercion_named_pipes_5145` already recommends in its own description, applied to a plane
where it is forced rather than optional, and it is recorded in a form that runs: the efsrpc
rule's true-negative fixture *is* an `lsarpc` bind. *Reopen when* the host plane gains the
source of a bind — a Sysmon schema that carries it, or an ingestion path that joins 17/18 to
the 5145 for the same session — at which point a principal-shaped filter becomes expressible
and the rule becomes writable.

That caveat has now been partly discharged (#235). The premise — that Sysmon emits an 18 for
a remote SMB pipe open at all, attributed to `System` — was derived from where the kernel
services that open, and is now **observed**. Across 33 captured PipeEvent records from three
hosts, every remote-origin bind arrives as `Image=System`, `ProcessId=4` — 16 distinct pipe
names, including `\atsvc`, one of the two the atsvc/svcctl rule selects — while local binds in
the same captures carry their own image (`mmc.exe`, `PsExec.exe`), which is the true-negative
shape the fixtures assert. The shipped rule fires on that captured
record under the same engine the gate uses. The measurement is written up in
`docker/validation/labruns/2026-08-sysmon18-remote-pipe.md`, and the second-plane claim above
stands.

Three things that record keeps honest rather than letting the green tick imply. It is a
**third-party** capture — 2019–2020 Sysmon builds on other people's hosts, not our shipped
`sysmonconfig-detection-lab.xml` at schemaversion 4.90 — so the fixtures moved to
`vendor-documented`, not `captured`, and #235 stays open for the first-party run. `\svcctl`
and `\efsrpc` were **not** directly observed; their behaviour is inferred from the shared
NPFS path that produced sixteen differently-named remote binds identically attributed. And the
capture corrected something no one had questioned: PipeEvent carries **no `User` field at
all**, which every fixture here had asserted. That strengthened rather than weakened the
argument for declining an lsarpc rule — there is no principal on this plane to filter on, not
merely an unhelpful one — but it is exactly the class of defect the ledger exists to catch,
found the only way it can be found.

The rules still fail **independently**: the efsrpc one is not keyed on `Image`, so a Sysmon
that attributes the kernel SMB path differently costs a one-value change to the atsvc/svcctl
rule and nothing else. And no gate here could have settled it — `check_near_miss` requires a
true negative to carry the *identical* `EventData` key set as its true positive, so by
construction no fixture in this manifest can exercise a missing-or-renamed-field case. That is
the right call for the gate, and it is why the answer was a capture rather than more CI.

**The PipeEvent block has a Command-and-Control reader now, and it is the one IOC-shaped rule
in the set.** `detections/sigma/command_and_control/smb_beacon_named_pipe_sysmon_17_18.yml`
reads four new names in the include list — `postex_`, `msagent_`, `status_`, `MSSE-` — the
default named pipes of the Cobalt-Strike-lineage SMB/TCP beacon, the egress-less peer-linked C2
channel that AdaptixC2 and the other CS-derived beacons reuse out of the box (htpx pair
`adaptix-smb-beacon` ↔ `smb-beacon-namedpipe`). It is deliberately unlike every other pipe rule
here. The svcctl/atsvc/spoolss/efsrpc rules key on a *protocol* invariant — a kernel SMB bind
attributed to `System`, a pipe created by something other than its legitimate owner — which an
operator cannot rename away. This one keys on *default names*, which an operator defeats the
moment they set a custom pipe name in the listener profile. That is stated plainly in the rule's
own description and false-positive block: it is the highest-fidelity, zero-false-positive *start*,
and the first arm to go dark against a tuned beacon. The durable signal — a pipe server that is
not a normal pipe server, paired with a workstation-to-workstation SMB session — lives on the
5145/proxy plane the blue entry describes, not on PipeEvent, which carries neither the SMB peer
nor a principal. Unlike the lateral-movement pipe rules, this one is **not yet corroborated by a
capture**: its two fixtures sit at `unverified` in `docker/validation/fixture-provenance.tsv`
until a beacon is filmed on the lab (stand one up with `dotfiles-Offense`'s `c2up adaptix`). The
rule reads both Sysmon 17 and 18 — the beacon creates its own pipe and the peer connects to it —
so neither half is pinned.

**The RegistryEvent block is read now, too.** The lab Sysmon config has long collected
Sysmon 12/13 for `\CurrentVersion\Run` and WDigest `UseLogonCredential`, and the table's
Priv Esc / Persistence row lists Sysmon 13 as a source, but no rule read either. It was the
same telemetry-ahead-of-detection hole as the pipe names, and one the `known-absent` ledger
could not flag, because T1547.001 and T1112 were never named anywhere. Two rules close it:
`detections/sigma/defense_impairment/wdigest_uselogoncredential_enabled_sysmon_13.yml` (the
value set to 1, no filter, since nothing legitimate on a supported build needs it) and
`detections/sigma/persistence/registry_run_key_suspicious_target_sysmon_13.yml` (a Run or
RunOnce value whose data launches from a user-writable path or through a script host,
with a DEPLOY-REQUIRED allowlist for per-user apps such as OneDrive). Both key on what was
written, not on which process wrote it.

**Collection** is the newest row and the weakest one, which is worth knowing before you
lean on it. Its detections — the T1005 read sweep and the T1560.001 archive step under
`detections/sigma/collection/` — key on *volume and destination* rather than on an
operation nothing benign performs, because reading and compressing files is ordinary
work. That makes them tuning-dependent in a way the AD rows are not: both ship a
`DEPLOY-REQUIRED` suppression list, and both are worth much less until it is filled. The
row earns its place because collection is the step between access and exfiltration and
leaving it blank hid a real sequence, not because these rules are as sharp as the
Kerberos ones.

**Exfil / C2 gained a Sigma half, and the reason is worth stating** because the row read
`network` alone for a long time and that was not an oversight. Wire detection is the right
plane for exfil that *leaves* — the Suricata and Zeek work catches bytes crossing an egress
boundary, and where the shape is ambiguous the ledger below records why T1041 and T1048 are
declined rather than guessed at. What no egress sensor can see is exfil that never crosses
one. **T1537 Transfer Data to Cloud Account** is that case: the attacker snapshots a volume,
grants restore rights to an account they control, and copies it from there, so the bytes move
inside the provider's own address space over the provider's own APIs. ATT&CK says as much in
its own description — the technique exists precisely because a defender watching for large
transfers *out* of the cloud environment is not watching for transfers *within* it.

`detections/sigma/cloud/aws_snapshot_share_external.yml` covers it, and it is the inverse of
the two CloudTrail rules beside it: `ModifySnapshotAttribute` and friends are **management**
events, in every trail by default, where `aws_s3_bulk_exfil` and `aws_data_destruction` both
go half-blind without S3 data-event logging. The rule ships two tiers because only one needs
tuning — a grant to `group: all` is public and fires with no allowlist at all, while a grant
to a named account is a finding only once the `DEPLOY-REQUIRED` list holds your own account
IDs. Deploy the public arm first.

Its blind spot is recorded in the rule rather than here, but the shape matters for the row:
the attacker's `CopySnapshot` runs in *their* account and never reaches your trail — the same
geometry that keeps `CopyObject` out of the S3 rule — so the grant is the only observable
there will ever be. A share → copy → un-share sequence also leaves the permission list clean,
which is why a posture sweep over currently-shared snapshots is not a substitute for the
event stream.

**The cloud rows have a second axis, and it is not a tactic.** Every cloud provider this
repo covers has two control planes — an *identity* plane (who exists, what they hold) and a
*resource* plane (what runs, what is read) — and a corpus can be deep on one and empty on
the other while a per-tactic map like the table above shows nothing wrong. That is what
happened to Azure. Six Entra/M365 identity detections existed - three Sigma rules in
`detections/sigma/cloud/` and three Sentinel joins in `detections/siem/sentinel/` -
AWS reached both planes, and Azure's resource plane had no rule at all: the provider read as
covered until you sorted by plane.

`detections/sigma/cloud/azure_vm_run_command.yml` is the first rule on that plane, and it
brings a data source the table's prose did not name before — the **Azure Activity Log**,
alongside CloudTrail and GCP Cloud Audit Logs. T1651 Cloud Administration Command is the
technique worth having there first: Run Command executes an arbitrary script in a VM's guest
as SYSTEM or root through ARM alone, so a stolen Contributor token is remote code execution
without a guest credential, an RDP session, or a packet the guest's network sensors can see.
Activity Log is on by default, which makes it the cheapest resource-plane telemetry any
Azure estate has. The rule reads the operation and nothing else, and its own header explains
why a status allowlist — the obvious narrowing, and the one the paired htpx entry's hunting
query uses — is a silent miss in a shipped rule.

`detections/sigma/cloud/azure_keyvault_bulk_secret_read.yml` closes the other half, and it
carries a **telemetry prerequisite the Run Command rule does not**: Key Vault `AuditEvent` is
a diagnostic setting an estate has to switch on, where Activity Log is simply there. That is
why it lands second, and it is the honest caveat to attach to it — the rule is inert in a
tenant that has never configured vault diagnostics, and that is a collection gap rather than
a detection one. It counts distinct secrets per object id in a bucketed window rather than
read rate, the same breadth-per-identity shape `detections/sigma/vault/vault_bulk_secret_read.yml`
uses for HashiCorp Vault; the two are deliberately tuned to the same threshold so an analyst
tuning one credential store starts from the same number in the other.

**It happened to GCP as well, and this document is why it stayed hidden.** The plane sentence
that opens this section used to read "AWS and GCP both reached their resource planes" - written while the Azure gap
was being closed, with GCP asserted rather than checked. It was false. All three GCP rules
were identity or logging plane (`detections/sigma/cloud/gcp_iam_policy_backdoor.yml` T1098,
`detections/sigma/cloud/gcp_service_account_key_created.yml` T1098.001,
`detections/sigma/cloud/gcp_audit_log_sink_deleted.yml` T1685.002), and the resource plane was
as empty as Azure's had been. That made the wrong sentence load-bearing rather than merely
untidy: a ledger asserting a plane is covered is a reason for the weekly `/coverage-gap` sweep
not to look there, so the error hid the gap it described. Correcting it is what made the hole
derivable again (#305). The lesson is about the axis, not about GCP - sort by plane one
provider short and it returns the same clean bill as the per-tactic map it was invented to
distrust.

`detections/sigma/cloud/gcp_gce_metadata_startup_script.yml` is the first rule on GCP's
resource plane, and it is T1651 a second time because the same argument picks it. A
`startup-script` key written into an instance's metadata is run by the guest environment agent
as root or SYSTEM at the next boot, so a stolen Compute Instance Admin token is remote code
execution with no SSH key, no open port and no guest credential - and Compute **Admin Activity**
logs are always on and cannot be disabled, which makes this the cheapest resource-plane
telemetry GCP has, exactly as Activity Log was for Azure. Two details are worth carrying out of
the rule because they generalise. First, Google **redacts the metadata request body** for
`setMetadata`, so the payload is not in the log and the detection has to read the list of key
NAMES the call added or modified instead. Second, the key names are enumerated rather than
substring-matched: there are six spellings across Linux and Windows, and the `-url` forms fetch
the script at boot so its bytes never enter the log at all. The key name is the whole signal,
which is why a `contains` on "startup" would be both too loose and, where it matters, no
better.

The GCS half of the same upstream pair is declined rather than deferred, on telemetry: see
"Declined coverage" below. The asymmetry inside one provider is the point - Admin Activity is
free and immutable, Data Access is off until someone turns it on, and a plane is only as
coverable as the log that records it.

**Impact is the one row that spans both layers**, and it is worth understanding why
rather than reading `sigma, network` as a formatting quirk. Most of the tactic is host
work — the T1489 teardown, T1490 recovery inhibition, and T1485/T1486 payload rules under
`detections/sigma/impact/`. But T1496.001 Compute Hijacking has no host invariant this
repo can reach: the giveaway is a conversation with a mining pool, and the corroborating
tell the Offense companion asks for — a process pegged near 100% CPU — needs resource
telemetry no Sysmon config emits at any level. So it lives on the wire, in
`detections/network/zeek/cryptomine-pool.zeek`, and the `network` in that column is that
one detection.

A consequence to hold on to: **T1496.001 is covered but will never appear in
`detections/navigator/COVERAGE.md`.** That roll-up is generated from the Sigma tree alone, so a
network-only detection reads as "0" there — the same documented caveat that already
applies to most of the Command-and-Control tactic (whose host Sigma coverage is the single
SMB-named-pipe beacon rule; its egress channels — domain fronting, DNS/ICMP/TLS/HTTP/web-service
C2 — remain network- or siem-only and so read as uncounted there) and to the
`detections/siem/` absence detections.
Do not "fix" the coverage report to compensate; the report is Sigma coverage, not total
coverage, and that is stated where it is generated.

That is also why T1496.001 stays in the marker below even though the detection now
exists. The marker means *"the Sigma corpus does not cover this"*, which is still true
and will stay true — `check-methodology.sh` computes coverage from `detections/sigma/`
only. Removing the id would fail the build, not celebrate the win.

**T1071.001 Web Protocols is the second entry of that kind**, added with
`detections/network/zeek/http-c2.zeek`. The rest of the C2 corner was already on the
wire — DNS (T1071.004), ICMP (T1095), tunnels (T1572), the TLS fingerprint (T1573.002) —
but a plain HTTPS implant riding 443 to a redirector tripped none of them. The invariant
is statistical rather than structural: jitter randomizes each callback interval but not
the distribution, so a low coefficient of variation over enough samples survives the
jitter, a rotated domain, and TLS. Same caveat as T1496.001 — it will read "0" in
`COVERAGE.md` forever, and that is the report being honest about what it counts.

**The `detections/siem/` absence detections are the third kind, and the ledger below was
missing them.** Four techniques are covered by this repo and will never appear in
`COVERAGE.md` for the same reason the network plane does not — the roll-up reads
`detections/sigma/` only:

- **T1558.001 Golden Ticket** (4769 with no preceding 4768) and **T1558.002 Silver Ticket**
  (4624 with no preceding 4769) — `detections/siem/sentinel/golden_ticket_4769.yaml`,
  `detections/siem/sentinel/silver_ticket_4624.yaml`, and the matching stanzas in
  `detections/siem/splunk/correlation_searches.conf`.
- **T1557.001 Name Resolution Poisoning and SMB Relay** (4624 workstation/source mismatch) —
  `detections/siem/sentinel/ntlm_relay_4624.yaml` and the same correlation file.
- **T1568.002 DGA** (vowel-poor NXDOMAIN bursts) — `detections/network/zeek/dns-c2.zeek`.

The first three are there because **Sigma cannot express an absence**: "this event without
that other event inside a window" is a backend-correlation shape, not a detection block. So
they live where the correlation engine does, and the coverage report reads zero for them
forever. That is the report being honest about what it counts, exactly as it is for the C2
corner — but until now the ledger recorded only the `detections/network/` half of that story, which is
why the weekly `/coverage-gap` routine could keep re-deriving these four as holes. Recording
them here is the whole purpose of the ledger.

**The Entra sign-in plane is the fourth kind, and it is a join rather than an absence.**
Two more techniques are covered here and will read zero in `COVERAGE.md` for the same
reason:

- **T1078.004 Cloud Accounts** (a burst of failed interactive sign-ins for one principal
  followed by a success in the same window) —
  `detections/siem/sentinel/entra_valid_accounts_signin.yaml`.
- **T1566.002 Spearphishing Link** (AiTM session-token replay: an interactive
  authentication from one ASN, then non-interactive sign-ins for that principal from a
  different one inside the token's life) —
  `detections/siem/sentinel/entra_aitm_token_replay.yaml`.

Both are field-to-field comparisons across two sign-in tables, so they are the same shape
as the Kerberos and relay detections above rather than a new kind of problem — Sigma has
no way to say "these two events disagree about where the user is". They sit on a logsource
the repo already ingests: `entra_device_code_signin.yaml` established `SigninLogs` here,
and the AiTM rule adds `AADNonInteractiveUserSignInLogs` alongside it.

What each one deliberately does **not** do is worth recording, because both invariants are
weak if stated carelessly. The valid-accounts rule reports the ASN of the winning sign-in
but does not gate on it — gating would drop the stuffing hit that lands from a residential
proxy in the user's own country. And the AiTM rule alerts on the auth-vs-token *split*,
never on a single anomalous-location sign-in, because travel and VPNs produce those all
day; a real user's token is used from where they authenticated, and that is the whole
signal.

**Discovery no longer rests on one data source.** Nine of its techniques used to hang on
`detections/sigma/discovery/host_recon_command_burst.yml` alone, so a tuned-out
process-creation policy or one EDR-blind host took most of the tactic with it. Two rules
on independent feeds now sit beside it — `local_group_enum_sweep_4798_4799.yml` (SAM-R
local-group enumeration, the path SharpHound takes in-process without writing a 4688 at
all) and `host_enum_srvsvc_wkssvc_5145.yml` (the srvsvc/wkssvc enumeration pipes, on a
5145 feed the coercion rules already require), and `host_recon_powershell_4104.yml` closes
the last of it: the five techniques that still hung on that one file (T1007, T1016, T1018,
T1057, T1082) now have a second feed in PowerShell script-block logging.

**Two of its techniques were covered in name only.** T1087.002 / T1069.002 accounted as
covered through `detections/sigma/discovery/sharphound_ldap_sweep_4662.yml`, a fan-out
detector (≥ 100 distinct objects in 10 minutes), while the hand-run form of the same
techniques — a few broad, revealing LDAP filters for Kerberoastable accounts, the
`userAccountControl` bitfield, `adminCount=1` — never approaches that threshold. It was
also the one htpx blue entry (`ldap-recon-4662`) nothing here claimed and nothing below
declined. `detections/sigma/discovery/ldap_recon_search_filter_1644.yml` keys on the
filter content itself, which only 1644 carries, and states the prerequisite plainly: 1644
is off by default and the rule is inert without the NTDS Field Engineering setting.
`detections/sigma/discovery/ldap_recon_property_reads_4662.yml` is the fallback for
directories without it, counting the SPN / UAC property GUIDs those filters read one
layer down, labelled the noisier arm because it needs a read SACL and cannot tell a
targeted filter from the same properties read inside a broader sweep (#284).

That last one is worth a sentence, because it is not a duplicate of the 4688 rule with
different keywords. Every selection in `host_recon_command_burst` requires a PROCESS to be
created with a known `Image` basename, so an operator running their situational awareness
inside one PowerShell session — `Get-Process`, `Get-ComputerInfo`, `Get-NetIPConfiguration`
— creates no process and emits nothing there at all. 4104 sees it, survives a renamed
binary (a cmdlet name is not a file on disk), and survives the process-creation feed being
off. It needs Script Block Logging turned on, the same shape of ingestion precondition the
4663 rules carry for their SACL.

Its own limit, recorded so it is not rediscovered: 4104 logs a script BLOCK, so a
monolithic `.ps1` doing all the recon at once is one event and will not trip a
distinct-block count. The interactive operator is what it adds; a scripted one is caught by
the 4688 twin only if the script shells out.

**The AD CS row's tail is written, and it is experimental for a stated reason.** The
row names three stages; the Sigma side sees the first two, part of the third, and now the
end state. Coercion is `coercion_named_pipes_5145` and its Sysmon 18 companion; the relay
is the SIEM plane's `ntlm_relay_4624` correlation. The certificate request is
`detections/sigma/privilege_escalation/adcs_esc1_san_mismatch_4886.yml`, which surfaces every
4886/4887 at `informational` for the SAN-vs-requester comparison an analyst (or a backend
correlation) makes. The filename names that triage question; the rule does not perform the
comparison, because Sigma cannot compare two fields. ESC8's end state - a DC's
machine-account certificate obtained through the relay, then used to authenticate and
DCSync as that DC - is invisible on the 4662 side and that has not changed:
`dcsync_replication_4662` drops `$` subjects by design, `dcsync_non_dc_machine_account_4662`
allowlists the real DCs, and 4662 has no source address, so DCSync as `DC01$` from an
attacker host reads there as ordinary replication. The logon side is where the address
exists, and it is now
`detections/sigma/credential_access/dc_account_pkinit_non_dc_4768.yml`: a 4768 for a DC
machine account with certificate pre-authentication (PreAuthType 16, PKINIT) from a client
address that is not a DC. The invariant is that a DC's own account should only ever obtain
a TGT from a DC address. It ships `experimental` with two DEPLOY-REQUIRED lists (the DC
accounts in the selection, so it is inert until filled, and the DC addresses in the filter)
because its false-positive profile is still unmeasured: the lab has captured no DC-account
PKINIT of any kind, and the rule's own `falsepositives` - RODCs, re-addressed DCs, DC-to-DC
Kerberos through a load balancer, machine-certificate PKINIT on a DC - are the hypotheses
to measure, not a baseline. It leaves `experimental` when a lab run in
`docker/validation/labruns/` has measured them.

### Declined coverage (recorded, not planned)

Techniques with a documented attack in the red mirror and a deliberate decision **not**
to author a detection here. Recorded so the weekly `/coverage-gap` routine stops
re-deriving them, each with the condition that would reopen it:

- **T1090.004 Domain Fronting** — the invariant is TLS SNI ≠ the inner HTTP `Host`, which
  is only visible with a TLS-inspecting proxy. Without decryption Zeek cannot see the
  inner Host at all, so a script would be inert on the exact path it appears to cover —
  the same reason the S3 rule refuses a `CopyObject` branch. *Reopen when* a
  TLS-inspecting proxy is part of the lab stack.
- **T1102.002 Web Service C2** — a **host** detection, not wire work: the blue companion
  keys on Sysmon Event ID 3 (NetworkConnect), which
  `detections/sysmon/sysmonconfig-detection-lab.xml` does not enable. Event 3 is the
  loudest event Sysmon emits, and turning it on estate-wide to serve one technique — whose
  detection then reduces to an allowlist of trusted SaaS domains, an IOC-shaped rule this
  methodology argues against — is a poor trade. The corner is not unwatched: `http-c2.zeek`
  catches a beacon *to* a legitimate web service on cadence alone, with no new host
  telemetry. *Reopen when* the Sysmon baseline graduates to a production config that
  carries Event 3 anyway.
- **T1041 Exfiltration Over C2 Channel, T1048 Exfiltration Over Alternative Protocol** —
  declined because the only invariant this repo can reach does not separate them from what
  it already claims. `detections/network/zeek/reverse-tunnel.zeek` fires on duration plus
  bidirectional volume: a single external session that lives far longer and moves far more
  bytes than a normal client flow. That shape is a tunnel (T1572, which the script does
  claim), or exfil over the C2 channel (T1041), or exfil over a different protocol (T1048),
  and the wire evidence is identical in all three. Tagging the script with T1041/T1048
  would assert a discrimination the detection does not make — coverage reading as more
  specific than it is, which is the failure the `known-absent` ledger exists to prevent,
  pointed the other way. The script says as much itself: it "fires on the shape and lets
  triage split them". Triage splits them; the detection does not.
  A dedicated rule is not the answer either, for the same reason T1102.002 is declined:
  there is no host-side invariant in the ingestion set. Separating exfil from tunneling
  needs either content inspection or per-process network byte counts, and the Sysmon
  baseline carries no Event 3 at all. *Reopen when* the stack gains content inspection (a
  DLP or TLS-inspecting proxy — the same trigger as T1090.004) or per-process network
  volume telemetry, either of which makes the split expressible rather than assumed. Note
  the egress corner is watched meanwhile: the shape fires, it is just filed under T1572.
- **T1526, T1580, T1069.003 cloud discovery** — declined on the red side's own assessment:
  the Offense entry ships unpaired because the activity is read-only, low-signal, and lands in
  GCP Data Access telemetry that is off by default. *Reopen when* Data Access logging is
  enabled in the lab project.
- **T1530 Data from Cloud Storage, on GCS specifically** — declined on telemetry, and the one
  entry here that is scoped to a PROVIDER rather than to a technique.
  `detections/sigma/cloud/aws_s3_bulk_exfil.yml` covers T1530 on S3, so the technique is not
  a hole in the corpus; what is declined is a GCS twin of it. `storage.objects.get` and
  `storage.objects.list` are **Data Access** logs (`DATA_READ`), off by default and enabled
  per-service in `auditConfigs`, so the rule would be inert on most estates — the same
  argument that declines T1526/T1580/T1069.003 above, and the upstream blue entry
  (`gcp-gcs-exfil-audit`) makes the connection itself, calling it "the same telemetry gap
  that ships `gcp-enum-recon` unpaired". Note the contrast with its sibling on the same
  plane: `detections/sigma/cloud/gcp_gce_metadata_startup_script.yml` ships because Compute
  Admin Activity is always on. One provider, two resource-plane techniques, and the log — not
  the technique — decides which is coverable. *Reopen when* GCS Data Access logging is
  enabled in the lab project, the same trigger as the discovery row above.

  **This decline carries no `known-absent` marker id, and that is correct rather than an
  oversight.** The marker gate reads the Sigma corpus, not the corpus per provider, and
  `aws_s3_bulk_exfil` already tags `attack.t1530` — so adding T1530 to the list on the next
  line would fail the build with "declared known-absent … but a rule covers it". A
  provider-scoped decline can only live in this prose. Do not "fix" the omission.

<!-- methodology-check: known-absent = T1041, T1048, T1069.003, T1071.001, T1071.004, T1078.004, T1090.004, T1095, T1102.002, T1496.001, T1526, T1557.001, T1558.001, T1558.002, T1566.002, T1568.002, T1572, T1573.002, T1580 -->
<!-- Techniques this document names but the SIGMA corpus does not cover — which is not
     the same as "no detection exists". Two classes live here:
       (a) COVERED, but not by Sigma — two planes, both invisible to this gate and to
           COVERAGE.md, which read detections/sigma/ only. Dropping any id here would
           fail the build.
             network/  — T1496.001 (zeek/cryptomine-pool.zeek), T1071.001
                         (zeek/http-c2.zeek), T1071.004 and T1568.002 (zeek/dns-c2.zeek),
                         T1095 (zeek/icmp-tunnel.zeek), T1572 (zeek/reverse-tunnel.zeek),
                         T1573.002 (zeek/tls-c2.zeek).
             siem/     — the ABSENCE detections, which Sigma cannot express at all:
                         T1558.001 (sentinel/golden_ticket_4769.yaml), T1558.002
                         (sentinel/silver_ticket_4624.yaml), T1557.001
                         (sentinel/ntlm_relay_4624.yaml), each with a matching stanza in
                         splunk/correlation_searches.conf. And the Entra sign-in JOINS,
                         same reason: T1078.004
                         (sentinel/entra_valid_accounts_signin.yaml) and T1566.002
                         (sentinel/entra_aitm_token_replay.yaml).
       (b) DECLINED, reasons and reopen-conditions in "Declined coverage" above —
           T1090.004, T1102.002, T1526, T1580, T1069.003, and T1041/T1048 (detected in
           effect by zeek/reverse-tunnel.zeek, but not claimed: its shape cannot separate
           exfil from the tunneling it already reports as T1572).
           NOT every decline appears here: T1530-on-GCS is declined above and carries no
           id, because aws_s3_bulk_exfil already covers T1530 and this gate would reject
           it. A decline scoped to one PROVIDER has no representation in a marker keyed
           on techniques, so the prose is its only home.
     Every other technique id in this file must be tagged by a rule in detections/sigma/.
     Adding an id here is a deliberate act. Remove one only when a SIGMA rule starts
     covering it — and note the gate enforces that in both directions, so the decline
     ledger cannot rot: ship a rule tagged with one of these and CI fails until the prose
     above is updated too. -->

Every other ATT&CK id in this document is checked against the corpus on each change.

## The detection-engineering lifecycle

1. **Hypothesis** — "an attacker doing X leaves Y" (from ATT&CK or a Offense fold).
2. **Data check** — do we collect Y? If not, that's an ingestion ticket.
3. **Author** — write it as code in `detections/` (Sigma is the source of truth).
4. **Validate (purple)** — run the technique from Offense, confirm the rule fires.
5. **Tune** — allowlist known-good, threshold the noise.
6. **Deploy + document** — record data source, ATT&CK ID, and the validation.

## OPSEC / evidence hygiene

- **Case-first.** `mkcase` writes `case.md` (scope + authorization) first.
- **Everything in `~/cases`, never in the repo.**
- **Timeline + provenance** for every artifact (`note` drops timestamped lines).
- **Containers for the heavy stuff** — the lab is ephemeral and reproducible.
