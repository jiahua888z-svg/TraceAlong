// The sample lives only in memory. File names illustrate a review, not accessible paths.
function demoData(finished = false) {
  const at = (d, t) => '2027-03-' + d + 'T' + t + ':00+08:00'
  const mk = (n, names) =>
    names.map((name, j) => ({
      name,
      size: [49610, 3039488, 890642, 212788][j],
      hash: '',
      carried: n === 2 && j === 3,
    }))
  function sample(id, title, note, updated, cover, names) {
    const files = mk(1, names)
    return {
      id,
      title,
      note,
      updated,
      cover,
      done: false,
      round: 1,
      log: [{ author: '我', result: note, date: updated, round: 1 }],
      cards: [],
      grants: [],
      links: [],
      watches: [],
      jobs: [],
      review: [],
      files: files.map((f) => ({ ...f, status: '本次提交' })),
      versions: [{ number: 1, date: updated, note, files }],
    }
  }
  const a = sample(
    'spring',
    '春季巡展提案',
    '运输费已改为 12,800 元，提案和 PDF 待核对。',
    at(18, '09:42'),
    1,
    ['运输预算.xlsx', '巡展提案.pptx', '巡展提案.pdf', '出行说明.docx'],
  )
  a.versions = [
    {
      number: 1,
      date: at(12, '11:30'),
      note: '确定巡展路线，留存第一批材料。',
      files: mk(
        1,
        a.files.map((f) => f.name),
      ),
    },
    {
      number: 2,
      date: at(15, '16:35'),
      note: '更新展厅布置与运输预算，出行说明沿用第 1 版。',
      files: mk(
        2,
        a.files.map((f) => f.name),
      ),
    },
  ]
  a.files.forEach((f, j) => (f.status = ['已更新', '待核对', '待核对', '可沿用'][j]))
  a.review = a.files.slice(1, 3).map((f) => f.name)
  a.links = [
    { source: '运输预算.xlsx', target: '巡展提案.pptx' },
    { source: '巡展提案.pptx', target: '巡展提案.pdf' },
  ]
  a.log = [
    {
      round: 1,
      kind: 'agent',
      shared: true,
      date: at(15, '16:30'),
      author: 'agent A',
      result: '提案初稿已完成。',
      proof: '运输费暂按 9,600 元估算。',
      next: '等待正式运价。',
    },
    { round: 1, kind: 'version', date: at(15, '16:35'), author: '我', result: '已留存第 2 版，共 4 份。' },
    {
      round: 1,
      kind: 'agent',
      shared: true,
      date: a.updated,
      author: 'agent A',
      result: '按新报价更新运输预算。',
      proof: '承运方正式报价 12,800 元。',
      next: '核对受影响的提案和 PDF。',
    },
    {
      round: 1,
      kind: 'agent',
      shared: true,
      date: at(18, '10:05'),
      author: 'agent B',
      result: '已接续，确认两份关联成果受影响。',
      proof: 'agent A 记录的新报价和关联清单',
      next: '复核提案、重新导出 PDF。',
    },
  ]
  a.updated = at(18, '10:05')
  if (finished) {
    a.files = a.files.map((f, j) => ({ ...f, status: j === 3 ? '已沿用' : '本次提交', carried: j === 3 }))
    a.versions.push({
      number: 3,
      date: at(18, '10:26'),
      note: '提案与阅读版均已核对新报价，出行说明沿用上版。',
      files: a.files,
    })
    a.review = []
    a.note = '第 3 版已留存，3 份更新、1 份沿用。'
    a.updated = at(18, '10:26')
    a.log.push({ round: 1, kind: 'version', date: a.updated, author: '我', result: a.note })
  }
  return [
    a,
    sample('room', '青岚展厅布置', '入口展墙的尺寸已经确认。', at(18, '09:08'), 2, [
      '展厅平面图.pdf',
      '展品清单.xlsx',
    ]),
    sample('poster', '春季海报设计', '第二稿新增夜场开放时间。', at(18, '08:51'), 3, [
      '夜场海报.png',
      '春季视觉说明.pdf',
    ]),
    sample('reader', '志愿者手册', '补充了两条观众引导路线。', at(17, '14:06'), 4, [
      '志愿者手册.docx',
      '志愿者手册.pdf',
    ]),
  ]
}
