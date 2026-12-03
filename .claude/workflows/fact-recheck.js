export const meta = {
  name: 'fact-recheck',
  description: 'Skeptic re-verification of time-sensitive or UNVERIFIED facts (Screen Time API limits, entitlement process, Apple deadlines, tool versions, prices) against primary sources',
  whenToUse: 'monthly, and before any decision that rests on a limit/price/version/deadline; args {claims:[{claim,source}]} or none for the default list',
  phases: [{ title: 'Verify' }],
}
const DEFAULT = [
  'Whether a free Apple personal team can sign and run the Family Controls (individual) capability on a real device (brief D4)',
  'The process and typical wait for the Family Controls distribution entitlement, and whether each extension bundle ID needs its own approval (brief D4, risk 1)',
  'The maximum number of application/category/web-domain tokens in one ManagedSettings shield set (brief F2, ~50 UNVERIFIED)',
  'Whether WebDomain / WebDomainToken can be constructed from a domain string for ManagedSettings web blocking (brief F4)',
  'Whether .individual Screen Time authorisation revocation can be detected by the app and the DeviceActivity monitor (brief F8)',
  'Latest Xcode release, its minimum macOS, and the iOS SDK required for App Store uploads now',
  'Apple Developer Program price in Switzerland (brief D4 says 99 USD/year)',
  'Supabase CLI latest version and whether supabase test db (pgTAP) is still the documented test path',
  'Latest MobileBuildMCP (getsentry) version and install command',
]
const claims = (args && args.claims) || DEFAULT.map(c => ({ claim: c }))
const V = { type: 'object', properties: { claim: { type: 'string' }, verdict: { type: 'string', enum: ['confirmed', 'corrected', 'unverified', 'refuted'] },
  value: { type: 'string' }, source: { type: 'string' }, accessed: { type: 'string' } }, required: ['claim', 'verdict', 'source'] }
const res = await parallel(claims.map((c, i) => () => agent(
  `Find the current value of / verify: ${c.claim}${c.source ? ` (earlier source: ${c.source})` : ''}. Primary sources only (Apple developer docs and Apple staff forum answers, vendor docs, GitHub releases). If you cannot confirm from a primary source, verdict=unverified.`,
  { label: `fact:${i}`, phase: 'Verify', agentType: 'apple-researcher', schema: V })))
return res.filter(Boolean)
