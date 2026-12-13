export const meta = {
  name: 'screen-build',
  description: 'Mac: build features/screens (F1–F10 or wireframe screen IDs) in isolated worktrees, verify in the Simulator with the fake Screen Time adapter, adversarially review (incl. privacy), one fix round',
  whenToUse: 'ultracode on the Mac: args {screens:["F1","F9"], simulators:["<UDID>","<UDID>"]}',
  phases: [
    { title: 'Build', detail: 'ios-engineer per ID, own worktree + simulator' },
    { title: 'Verify', detail: 'ios-ui-verifier in the Simulator' },
    { title: 'Review', detail: 'four lenses: concurrency/correctness, a11y/HIG, App Review, privacy D7' },
    { title: 'Fix', detail: 'one fix round for block/major findings' },
  ],
}
// Note (2026-12-13): needs the MacBook (MobileBuildMCP + Simulator). The MacBook is broken since about 2026-12-10; iOS builds and tests currently run on GitHub Actions (.github/workflows/ci.yml) instead.

const a = args || {}
const screens = a.screens || []
const sims = (a.simulators || []).slice(0, 2) // 16 GB Mac: at most 2 simulators at once
if (!screens.length || !sims.length) throw new Error('args need screens[] and simulators[] (UDIDs from list_sims)')
const phase = 'Read CLAUDE.md first. While it says PHASE: 0 there is no Apple Developer account: build with apps/ios/project.yml only, all Screen Time behaviour through FakeScreenTimeAdapter (screen-time-adapter skill), real FamilyControls code only inside #if UNGOON_FAMILY_CONTROLS.'

const BUILT = { type: 'object', properties: {
  worktree: { type: 'string', description: 'absolute path of the worktree you worked in' },
  branch: { type: 'string' }, files: { type: 'array', items: { type: 'string' } },
  build_ok: { type: 'boolean' }, tests: { type: 'string' }, screenshots: { type: 'array', items: { type: 'string' } },
  criteria: { type: 'string', description: 'each acceptance criterion: met / not met / why' }, questions: { type: 'array', items: { type: 'string' } } },
  required: ['worktree', 'build_ok', 'tests', 'criteria'] }
const FINDINGS = { type: 'object', properties: { findings: { type: 'array', items: { type: 'object', properties: {
  severity: { type: 'string', enum: ['block', 'major', 'minor'] }, check: { type: 'string' }, evidence: { type: 'string' }, ref: { type: 'string' } },
  required: ['severity', 'check', 'evidence'] } } }, required: ['findings'] }

const LENSES = [
  ['concurrency', 'Swift 6 concurrency and correctness: isolation, Sendable, races, state-machine gaps, error/edge states (authorisation denied/revoked, shield silently missing).', undefined],
  ['a11y-hig', 'Accessibility and HIG: Dynamic Type, VoiceOver labels, 44 pt, contrast, Reduce Motion, String Catalog, explain-before-system-prompt, supportive non-shaming copy.', undefined],
  ['app-review', 'App Review and privacy labels: Family Controls usage, data collection vs PrivacyInfo.xcprivacy, account deletion, SIWA, no treatment claims.', 'app-review-auditor'],
  ['privacy', 'Brief D7: nothing that identifies an app, site, domain or Screen Time token leaves the device (network, push, logs, partner-visible UI); no analytics/ad SDKs.', 'privacy-reviewer'],
]

const results = []
for (let i = 0; i < screens.length; i += sims.length) {
  const chunk = screens.slice(i, i + sims.length)
  log(`chunk ${i / sims.length + 1}: ${chunk.join(', ')}`)
  const done = await pipeline(
    chunk,
    (id, _o, k) => agent(`${phase}\nImplement ${id} in apps/ios. Use simulator UDID ${sims[k]} only. Follow the spec-lookup, swiftui-conventions, screen-time-adapter and ios-build-verify skills. Work on a branch named screen/${id}. Return the absolute worktree path.`,
      { label: `build:${id}`, phase: 'Build', agentType: 'ios-engineer', isolation: 'worktree', schema: BUILT }),
    (built, id, k) => agent(`Verify ${id}. The app is built in worktree ${built.worktree} (cd there). Simulator UDID ${sims[k]}. Engineer report: ${JSON.stringify(built)}`,
      { label: `verify:${id}`, phase: 'Verify', agentType: 'ios-ui-verifier', schema: FINDINGS })
      .then(v => ({ built, ui: v ? v.findings : [] })),
    (s, id) => parallel(LENSES.map(([key, lens, type]) => () =>
      agent(`Review the diff for ${id} in ${s.built.worktree} (git diff main...HEAD there). Lens: ${lens} Report only real problems with file:line evidence; when unsure mark minor (privacy: when unsure mark major).`,
        { label: `review:${id}:${key}`, phase: 'Review', agentType: type, schema: FINDINGS })))
      .then(rs => ({ ...s, review: rs.filter(Boolean).flatMap(r => r.findings) })),
    (s, id, k) => {
      const must = [...s.ui, ...s.review].filter(f => f.severity !== 'minor')
      if (!must.length) return { id, ...s, fixed: null }
      return agent(`Fix these findings for ${id} in worktree ${s.built.worktree} (cd there, stay on its branch), then rerun the ios-build-verify skill on simulator ${sims[k]}:\n${JSON.stringify(must, null, 1)}`,
        { label: `fix:${id}`, phase: 'Fix', agentType: 'ios-engineer', schema: BUILT })
        .then(f => ({ id, ...s, fixed: f }))
    },
  )
  results.push(...done.filter(Boolean))
}
return results.map(r => ({ id: r.id, worktree: r.built.worktree, branch: r.built.branch, build_ok: (r.fixed || r.built).build_ok,
  tests: (r.fixed || r.built).tests, open_minor: [...r.ui, ...r.review].filter(f => f.severity === 'minor'),
  fixed_count: r.fixed ? [...r.ui, ...r.review].filter(f => f.severity !== 'minor').length : 0, questions: r.built.questions || [] }))
