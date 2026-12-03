export const meta = {
  name: 'docs-sweep',
  description: 'NUC: apply one change across the Ungoon vault pack file by file, verify each edit, then grep for leftovers',
  whenToUse: 'any pack-wide wording or decision change; args {change:"…", files:["00 Product Brief.md",…], leftoverRegex:"…"}',
  phases: [{ title: 'Edit' }, { title: 'Check' }, { title: 'Sweep' }],
}
const a = args || {}
if (!a.change || !a.files) throw new Error('args need change and files[]')
const VAULT = '/mnt/data/samba/shared/obsidian/Personal/05_Projects/Ungoon'
const R = { type: 'object', properties: { file: { type: 'string' }, summary: { type: 'string' }, ok: { type: 'boolean' }, problems: { type: 'array', items: { type: 'string' } } }, required: ['file', 'summary', 'ok'] }
// The brief goes first and alone: every other doc follows it.
const order = [...a.files].sort((x, y) => (x.startsWith('00 ') ? -1 : y.startsWith('00 ') ? 1 : 0))
const first = order[0].startsWith('00 ') ? [order.shift()] : []
const edit = f => agent(`Edit "${VAULT}/${f}" for this change: ${a.change}\nFollow the vault-docs-style skill. ${f.startsWith('00 ') ? '' : 'The brief has already been updated; make this file agree with it.'} Touch only what the change needs.`,
  { label: `edit:${f}`, phase: 'Edit', agentType: 'spec-keeper', schema: R })
const check = (r, f) => agent(`Check the edit to "${VAULT}/${f}" (change: ${a.change}). Is it consistent with 00 Product Brief.md, in house style (vault-docs-style skill), does it keep the D7 privacy wording intact, and did it leave unrelated text untouched? Report ok=false with problems if not. Do not edit.`,
  { label: `check:${f}`, phase: 'Check', schema: R }).then(c => ({ edit: r, check: c }))
const done = []
for (const f of first) done.push(await check(await edit(f), f))
done.push(...(await pipeline(order, edit, check)).filter(Boolean))
const sweep = a.leftoverRegex ? await agent(`Run: grep -rniE "${a.leftoverRegex}" "${VAULT}" and classify each hit as intentional (history, decision log) or leftover. Return leftovers only as problems.`,
  { label: 'sweep', phase: 'Sweep', schema: R }) : null
return { done, sweep, next: 'run scripts/sync-specs.sh, update docs/knowledge/INDEX.md if IDs moved, add a weekly-log entry' }
