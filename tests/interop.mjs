import { Client } from '@modelcontextprotocol/sdk/client/index.js'
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js'
import { writeFileSync } from 'node:fs'
import { join, relative, isAbsolute } from 'node:path'
const client = new Client({ name: 'tracealong-fixture', version: '2.0' })
const args = JSON.parse(process.env.TA_ARGS || '[]')
const env = {
  HOME: process.env.HOME,
  CFFIXED_USER_HOME: process.env.CFFIXED_USER_HOME,
  TA_FIXTURE_ROOT: process.env.TA_FIXTURE_ROOT,
}
if (!args.length) env.TRACEALONG_TOKEN = process.env.TRACEALONG_TOKEN
await client.connect(new StdioClientTransport({ command: process.argv[2], args, env }))
async function call(name, input) {
  const r = await client.callTool({ name, arguments: input })
  if (r.isError) throw Error(name + ' failed')
  return JSON.parse(r.content[0].text)
}
try {
  const names = (await client.listTools()).tools.map((t) => t.name)
  if (!names.includes('trace_checkpoint')) throw Error('missing writer')
  const resume = await call('trace_resume', args.length ? { query: '巡展策划' } : {})
  const update = {
    requestID: 'interop-one',
    result: '第一端已复核',
    proof: '示例清单',
    next: '第二端验证',
    revision: resume.revision,
  }
  if (args.length) {
    if (resume.state !== 'none') throw Error('nonempty home')
    const s = await call('trace_start', { topic: '巡展策划', period: '2027-03' })
    if (!s.created || !s.workdir) throw Error('workspace not created')
    const rel = relative(env.HOME, s.workdir)
    if (rel.startsWith('..') || isAbsolute(rel)) throw Error('not a temporary project')
    writeFileSync(join(s.workdir, '成果.csv'), '场次,12', { flag: 'wx' })
    Object.assign(update, { revision: s.revision, projectID: s.projectID, outputs: ['成果.csv'] })
  }
  const result = await call('trace_checkpoint', update)
  if (!result.saved || (args.length && !result.delivery?.archived)) throw Error('receipt missing')
  console.log('TypeScript SDK · write PASS', args.length ? 'persistent' : 'single')
} finally {
  await client.close()
}
