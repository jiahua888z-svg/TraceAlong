'use strict'
;(() => {
  const q = (sel) => document.querySelector(sel),
    side = q('#side'),
    bar = q('#bar'),
    view = q('#view'),
    panel = q('#panel')
  const bridge = window.webkit?.messageHandlers?.trace
  const esc = (v) =>
    String(v ?? '').replace(
      /[&<>"']/g,
      (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c],
    )
  const i = (key, n = 18) =>
    (window.glyphs[key] || window.glyphs.FileText).replace(
      '<svg ',
      '<svg aria-hidden="true" width="' + n + '" height="' + n + '" ',
    )
  const last = (p) => p.versions[p.versions.length - 1],
    art = (p) => '<span class="art c' + Number(p.cover) + '"></span>'
  const menu = [
    ['home', 'Route', '轨迹'],
    ['detail', 'Layers', '事项'],
    ['history', 'History', '交付历史'],
    ['gallery', 'BookOpen', '事项簿'],
    ['map', 'Orbit', '星图'],
    ['protect', 'ShieldCheck', '原件保护'],
    ['context', 'Library', '资料卡'],
    ['access', 'UsersRound', '单项授权'],
    ['team', 'UsersRound', '项目协作'],
    ['storage', 'Database', '数据管理'],
    ['agents', 'Sparkles', '我的 agent'],
  ]
  let demo = !bridge,
    mine = [],
    connections = [],
    preset = '',
    samples = demoData(),
    page = 'home',
    id = '',
    tab = 'files',
    timer,
    history = [],
    busy = false,
    stamp = '',
    polling = false
  const items = () => (demo ? samples : mine.filter((x) => !x.archived))
  const current = () => items().find((p) => p.id === id) || items()[0]
  const when = (s, long = false) => {
    if (!s) return '暂无记录'
    const d = new Date(s),
      n = demo ? new Date('2027-03-18T10:26:00') : new Date()
    if (isNaN(d)) return '时间未知'
    const tm = d.toTimeString().slice(0, 5)
    if (long) return d.getFullYear() + ' 年 ' + (d.getMonth() + 1) + ' 月 ' + d.getDate() + ' 日　' + tm
    if (d.toDateString() === n.toDateString()) return tm
    n.setDate(n.getDate() - 1)
    return d.toDateString() === n.toDateString()
      ? '昨天'
      : (d.getFullYear() !== new Date().getFullYear() && !demo ? d.getFullYear() + '/' : '') +
          (d.getMonth() + 1) +
          ' 月 ' +
          d.getDate() +
          ' 日'
  }
  const sz = (s) =>
    s >= 1048576 ? (s / 1048576).toFixed(1) + ' MB' : s > 1024 ? (s / 1024).toFixed(1) + ' KB' : s + ' B'
  const btn = (a, label, cls = 'minor', key = '') =>
    '<button type="button" class="' +
    cls +
    '" data-do="' +
    esc(a) +
    '"' +
    (key ? ' title="' + esc(key) + '" aria-label="' + esc(key) + '"' : '') +
    '>' +
    label +
    '</button>'
  function flash(s) {
    let f = panel.open ? q('#err') : q('#flash')
    if (!f) return
    f.textContent = s
    f.hidden = false
    if (f.id === 'flash') {
      clearTimeout(timer)
      timer = setTimeout(() => (f.hidden = true), 4500)
    } else f.scrollIntoView({ block: 'nearest' })
  }
  function err(e) {
    flash(e?.message || String(e))
  }
  function update(res) {
    if (!res.projects) return
    stamp = res.stamp
    connections = res.agents || []
    mine = res.projects.map((p) => ({
      ...p,
      extraWarning: p.watches.some((w) => w.enabled && ['missing', 'failed', 'limit'].includes(w.state)),
      files: (last(p)?.files || []).map((f) => ({
        ...f,
        status: p.review.includes(f.name) ? '待核对' : f.carried ? '已沿用' : '本次提交',
      })),
    }))
  }
  async function ask(action, args = {}) {
    if (!bridge) throw Error('这是离线预览。请用 TraceAlong.app 操作本机资料。')
    if (args.id && !('revision' in args)) {
      const target = mine.find((x) => x.id === args.id)
      if (target) args = { ...args, revision: target.revision }
    }
    const res = await bridge.postMessage({ action, args })
    update(res)
    return res
  }
  async function refresh(force = false) {
    if (!bridge || demo || busy || polling || panel.open || (!force && q('#commitLinks:not(:disabled)')))
      return
    polling = true
    const baseline = stamp
    try {
      const r = await bridge.postMessage({ action: 'poll', args: { stamp: force ? '' : baseline } })
      if (r.projects && !demo && !busy && !panel.open && stamp === baseline) {
        const top = view.scrollTop
        const list = q('.index')?.scrollTop,
          article = q('.paper')?.scrollTop
        update(r)
        render()
        view.scrollTop = top
        if (list && q('.index')) q('.index').scrollTop = list
        if (article && q('.paper')) q('.paper').scrollTop = article
        if (force) flash('已刷新')
      }
    } catch (e) {
      if (force) err(e)
    } finally {
      polling = false
    }
  }
  window.scanNotice = (ok) => (ok ? refresh() : !demo && flash('本轮原件保护未完成，请到原件保护页检查。'))
  function route(next, uid = '', section = '', push = true) {
    if (!section) section = next === 'detail' && !demo ? 'trail' : 'files'
    if (panel.open) panel.close()
    if (push && (next !== page || (uid && uid !== id) || tab !== section)) history.push([page, id, tab])
    if (history.length > 40) history.shift()
    page = next
    tab = section
    id = uid || current()?.id || ''
    render()
  }
  function open(id) {
    route('detail', id)
  }
  function switchSpace(toDemo) {
    if (!toDemo && !bridge) return about()
    demo = toDemo
    id = ''
    history = []
    journey.lastID = null
    route('home', '', 'files', false)
    if (!demo) refresh()
  }
  function render() {
    let p = current(),
      name = menu.find((m) => m[0] === page)[2]
    if (p) id = p.id
    const nav = ([key, icon, label]) =>
      btn(key, i(icon, 19) + '<span>' + label + '</span>', 'menu' + (key === page ? ' on' : ''), label)
    side.innerHTML =
      '<div class="brand"><img src="assets/logo.png" alt=""><div>TraceAlong<small>轨迹</small></div></div>' +
      nav(menu[10]) +
      menu.slice(0, 3).map(nav).join('') +
      '<div class="cap">浏览</div>' +
      menu.slice(3, 5).map(nav).join('') +
      '<div class="cap">工具</div>' +
      menu.slice(5, 9).map(nav).join('') +
      '<div class="sidefoot">' +
      nav(menu[9]) +
      nav(['help', 'CircleHelp', '使用说明']) +
      (bridge
        ? btn(
            'switch',
            i(demo ? 'FolderOpen' : 'BookOpenText', 18) +
              '<span>' +
              (demo ? '我的事项' : '查看示例') +
              '</span>',
            'menu ' + (demo ? 'inDemo' : ''),
            demo ? '我的事项' : '查看示例',
          )
        : '') +
      '<div class="menu">' +
      i(demo ? 'Feather' : 'HardDrive', 17) +
      '<span>' +
      (demo ? '示例空间' : '本机独立存储') +
      '</span></div></div>'
    const isWorkspace = ['protect', 'context', 'access', 'team'].includes(page)
    bar.innerHTML =
      '<div class="flex crumb">' +
      btn('collapse', i('PanelLeft', 19), 'iconbtn', '收起或展开侧栏') +
      (history.length ? btn('back', i('ChevronLeft'), 'iconbtn', '返回') : '') +
      name +
      (p && isWorkspace
        ? i('ChevronRight', 13) +
          '<select class="picker" aria-label="切换事项">' +
          items()
            .map(
              (x) =>
                '<option value="' +
                esc(x.id) +
                '" ' +
                (x.id === p.id ? 'selected' : '') +
                '>' +
                esc(x.title + (x.period ? ' · ' + x.period : '')) +
                '</option>',
            )
            .join('') +
          '</select>'
        : ['detail', 'history', 'map'].includes(page) && p
          ? i('ChevronRight', 13) + '<span class="cut">' + esc(p.title) + '</span>'
          : '') +
      (demo && page !== 'agents' ? '<small class="badge">虚构示例</small>' : '') +
      '</div><div class="tools">' +
      (!demo ? btn('refresh', i('RefreshCw', 16), 'iconbtn', '刷新本机与 agent 进展') : '') +
      btn('search', i('Search', 16) + '搜索事项或文件<small>⌘ K</small>', 'searchbtn') +
      (page === 'agents'
        ? ''
        : btn('create', bridge ? i('Plus', 16) + '新建事项' : i('CircleHelp', 16) + '预览说明', 'minor')) +
      '</div>'
    if (q('.picker')) q('.picker').onchange = (e) => route(page, e.target.value)
    view.dataset.page = page
    view.innerHTML = ''
    view.scrollTop = 0
    q('#app').classList.toggle('journey', page === 'home')
    if (page === 'home') home()
    else if (page === 'agents') setup.draw()
    else if (page === 'detail' || page === 'history') detail(page === 'history')
    else if (isWorkspace || page === 'storage') workspace.draw(page, p)
    else
      window.drawExtra(view, page, items(), p?.id, {
        icon: i,
        esc,
        open,
        select: (s) => {
          id = s
          const label = q('.crumb .cut')
          if (label) label.textContent = current()?.title || ''
        },
        go: route,
        save,
        create,
        restore,
        demo,
      })
  }

  const journey = { step: 2, exampleFinished: false, lastID: null }
  function home() {
    window.drawJourney(api, journey)
  }
  function iconFile(name) {
    return /\.xlsx?$|\.csv$/i.test(name) ? 'Sheet' : /\.pptx?$/i.test(name) ? 'Presentation' : 'FileText'
  }
  function rows(files) {
    return files
      .map(
        (f, j) =>
          '<div class="fileline"><span class="fileicon ' +
          iconFile(f.name) +
          '">' +
          i(iconFile(f.name), 21) +
          '</span><div style="min-width:0"><div class="cut" title="' +
          esc(f.name) +
          '">' +
          esc(f.name) +
          '</div><small class="dim">' +
          sz(f.size) +
          (f.hash ? '　·　' + esc(f.hash.slice(0, 10)) : '') +
          '</small></div><span class="status ' +
          (f.status === '待核对' ? 'red' : f.status === '可沿用' ? 'dim' : 'good') +
          '">' +
          esc(f.status || (f.carried ? '已沿用' : '本次提交')) +
          '</span></div>',
      )
      .join('')
  }
  function receipt(ev) {
    if (!ev.delivery) return ''
    try {
      const r = JSON.parse(
        new TextDecoder().decode(Uint8Array.from(atob(ev.delivery), (c) => c.charCodeAt(0))),
      )
      return r.archived
        ? '<p class="good">已核验第 ' +
            Number(r.number) +
            ' 版 · 新选 ' +
            Number(r.submitted) +
            ' 份，沿用 ' +
            Number(r.carried) +
            ' 份</p>'
        : '<p class="red">仅记下进展，未留版。需复核 ' + esc((r.affected || []).join('、')) + '</p>'
    } catch {
      return '<p class="red">请在历史版本里核实实际留存。</p>'
    }
  }
  function trail(p) {
    const records = [...(p.log || [])].reverse()
    return (
      '<div class="detailbar spaced"><b>第 ' +
      (p.round || 1) +
      ' 轮 · 全部记录 ' +
      records.length +
      ' 条</b>' +
      (demo ? '' : btn('record', i('Plus', 16) + '写进展')) +
      '</div>' +
      records
        .map(
          (ev) =>
            '<div class="journal"><div class="spaced"><b>' +
            esc(ev.author) +
            '　<span class="dim">第 ' +
            ev.round +
            ' 轮</span></b><span class="dim">' +
            when(ev.date, true) +
            '</span></div><p>' +
            esc(ev.result) +
            '</p>' +
            (ev.proof ? '<p class="meta">依据 / ' + esc(ev.proof) + '</p>' : '') +
            (ev.next ? '<p class="meta">下一步 / ' + esc(ev.next) + '</p>' : '') +
            receipt(ev) +
            (ev.shared && !demo ? btn('hideEvent:' + ev.id, '对 agent 隐藏此条', 'link red') : '') +
            '</div>',
        )
        .join('')
    )
  }
  function diffVersions(p, x) {
    const prev = p.versions.find((v) => v.number === x.number - 1)
    if (!prev) return rows(x.files)
    const names = new Map(prev.files.map((f) => [f.name, f]))
    const diff = x.files.map((f) => {
      const old = names.get(f.name)
      names.delete(f.name)
      const same = f.hash && old?.hash === f.hash
      const status = f.carried ? '沿用上版' : !old ? '本版新增' : same ? '重新提交 · 内容相同' : '本版更新'
      return { ...f, status }
    })
    const gone = [...names.keys()]
    return (gone.length ? '<p class="hint">移出本版　' + esc(gone.join('、')) + '</p>' : '') + rows(diff)
  }
  function detail(hist) {
    const p = current(),
      ps = items()
    if (!p) {
      view.innerHTML =
        '<div class="empty"><h2>还没有工作记录</h2><p>先在常用的 agent 里开始。它写入进展后，你就能在这里回看。</p>' +
        (connections.length
          ? btn('agents', '查看接入状态', 'primary')
          : btn('setup', '连接 agent', 'primary')) +
        '</div>'
      return
    }
    const v = last(p),
      draft = demo && p.id === 'spring' && p.versions.length === 2
    const tabs = [
      ['files', demo ? '成果文件' : '最新留存'],
      ['history', '历史版本　' + p.versions.length],
      ['trail', '工作记录'],
      ['links', '文件关联'],
    ]
    if (!demo) tabs.unshift(tabs.splice(2, 1)[0])
    const selected = hist ? 'history' : tab
    const content = hist
      ? [...p.versions]
          .reverse()
          .map(
            (x, j) =>
              '<details class="version" ' +
              (j === 0 ? 'open' : '') +
              '><summary>第 ' +
              x.number +
              ' 版　<span class="meta">' +
              when(x.date, true) +
              '　·　' +
              x.files.length +
              ' 份</span></summary>' +
              '<p class="progress">' +
              esc(x.note || '无补充说明') +
              '</p>' +
              (x.title
                ? '<p class="dim">' +
                  esc(x.title + (x.period ? ' · ' + x.period : '')) +
                  '　·　第 ' +
                  Number(x.round) +
                  ' 轮</p>'
                : '') +
              (x.progress ? '<p class="hint">当时的进展　' + esc(x.progress) + '</p>' : '') +
              (x.review?.confirmation
                ? '<p class="hint">核对依据　' + esc(x.review.confirmation) + '</p>'
                : '') +
              diffVersions(p, x) +
              (demo ? '' : btn('restore:' + x.number, i('FolderOutput', 16) + '另存整套', 'minor')) +
              '</details>',
          )
          .join('') || '<p class="empty">还没有留存记录。</p>'
      : selected === 'trail'
        ? trail(p)
        : selected === 'links'
          ? filesPanel.links(p)
          : (draft
              ? '<div class="callout"><b>两份文件需要核对</b><p>运输费从 9,600 元变为 12,800 元，请核对提案和导出的 PDF。</p></div>'
              : p.review.length
                ? '<div class="callout"><b>原件或关联成果需核对</b><p>' +
                  esc(p.review.join('、')) +
                  '</p>' +
                  btn('protect', '检查原件', 'link red') +
                  '</div>'
                : '') +
            '<div class="spaced"><b>' +
            (draft ? '第 3 版草稿' : v ? '第 ' + v.number + ' 版' : '未留存') +
            '　' +
            p.files.length +
            ' 份</b>' +
            (v && !demo ? btn('restore:' + v.number, i('FolderOutput', 16) + '另存整套', 'link') : '') +
            '</div>' +
            rows(p.files) +
            (p.files.length ? '' : '<div class="empty">选择本次要保留的文件。之后可以成套取回。</div>') +
            (v
              ? '<div class="hint">' +
                esc(
                  draft
                    ? '示例的第三版还在核对，两批历史仅供浏览。'
                    : v.note || '新留存取自本次选择的文件或明确沿用的副本。',
                ) +
                '</div>'
              : '') +
            (!demo && v
              ? '<div class="flex quick">' +
                btn('protect', i('ShieldCheck', 16) + '原件保护', 'link') +
                btn('export:' + p.id, i('FolderOutput', 16) + '导出事项', 'link') +
                btn('verify:' + p.id, i('FileCheck', 16) + '校验副本', 'link') +
                '</div>'
              : '')
    view.innerHTML =
      '<div class="desk"><div class="index"><div class="spaced"><h2>全部事项</h2><span class="dim">' +
      ps.length +
      '</span></div>' +
      ps
        .map((x) =>
          btn(
            (hist ? 'hist:' : 'open:') + x.id,
            art(x) +
              '<div style="min-width:0"><b class="cut">' +
              esc(x.title + (x.period ? ' · ' + x.period : '')) +
              '</b><span class="cut meta">' +
              (x.done ? '已完成　' : '') +
              when(x.updated) +
              '　·　' +
              (demo
                ? x.versions.length + ' 版留存'
                : (x.log || []).filter((ev) => ev.shared).length + ' 条共享进展') +
              '</span></div>',
            'recent-item ' + (x.id === p.id ? 'on' : ''),
          ),
        )
        .join('') +
      '</div><article class="paper">' +
      '<div class="spaced"><span class="meta">' +
      (p.done ? '已完成' : '进行中') +
      '　/　' +
      when(p.updated, true) +
      '</span><div class="flex">' +
      (p.hasFolder ? btn('revealWork', i('FolderOpen', 16) + '工作稿', 'link') : '') +
      btn('map', i('Orbit', 17) + '星图', 'link') +
      (demo ? '' : btn('edit', i('PencilLine', 17) + '编辑', 'link')) +
      '</div></div>' +
      '<h1>' +
      esc(p.title + (p.period ? ' · ' + p.period : '')) +
      '</h1><div class="progress">' +
      esc(p.log?.filter((ev) => ev.shared).at(-1)?.result || p.summary || p.note || '暂无进展说明') +
      '</div>' +
      '<div class="flex tabs">' +
      tabs
        .map(([val, label]) => btn('section:' + val, label, 'tab ' + (selected === val ? 'on' : '')))
        .join('') +
      '</div>' +
      content +
      '<div class="actionbar">' +
      (demo
        ? btn('switch', bridge ? '我的事项' : '预览说明', 'link')
        : btn('toggle', p.done ? '重新打开' : '标记完成', 'link')) +
      '<div class="flex">' +
      btn('handoff', i('Copy', 16) + '交接摘要') +
      (p.done
        ? ''
        : btn(
            'save',
            demo ? '查看留版示例' : '留存新版本',
            !demo && selected === 'trail' ? 'link' : 'primary',
          )) +
      '</div></div></article></div>'
  }
  function save(uid) {
    filesPanel.save(items().find((x) => x.id === uid))
  }
  function restore(uid, n) {
    workspace.restore(uid, n)
  }
  function about() {
    modal(
      'TraceAlong · 轨迹',
      '<div class="manual"><p><b>1.0.0 RC 2　·　' +
        (bridge ? 'Mac 发行候选版' : '离线演示') +
        '</b></p>' +
        '<p><b>开始</b>　' +
        (bridge
          ? '点「连接 agent」选常用客户端和授权目录。重新加载客户端后，直接在 agent 里开始工作。也可以只在本机使用。'
          : '示例只用虚构资料。点「体验配置」试选 agent 与资料目录，实际接入请在 Mac 端完成。') +
        '</p>' +
        '<p><b>留存与取回</b>　在事项中选取已保存的文件，核对沿用和移除清单。选「交付历史」另存整套，不覆盖旧文件。留存不表示已发送。</p>' +
        '<p><b>原件保护</b>　只对你单独指定的本机文件生效。应用运行时定期检查。原件备份和交付留存独立，无法防止同一块硬盘损坏。</p>' +
        '<p><b>agent 接续</b>　「我的 agent」管理长期连接。单项授权只作例外。外部客户端可能将内容发给模型，剪贴板也可能同步。</p>' +
        '<p><b>本机资料</b>　~/Library/Application Support/TraceAlongSpace。未额外加密。可从「数据管理」导出、核验及迁入旧资料。请先使用非敏感材料。</p>' +
        '<p>MIT　·　图标使用 Lucide。示例中的金额和人物均为虚构。</p></div>',
      btn('close', '知道了', 'primary'),
    )
  }

  function modal(title, body, footer = '') {
    panel.classList.remove('onboarding')
    panel.scrollTop = 0
    panel.innerHTML =
      '<div class="spaced"><h2 id="pTitle">' +
      esc(title) +
      '</h2>' +
      btn('close', i('X'), 'iconbtn', '关闭') +
      '</div>' +
      body +
      '<p id="err" role="alert" hidden></p>' +
      (footer ? '<div class="end">' + footer + '</div>' : '')
    if (!panel.open) panel.showModal()
  }
  function create(edit = false) {
    if (!bridge) return about()
    const p = edit ? current() : null,
      c = p?.cover || (mine.length % 4) + 1
    modal(
      p ? '编辑事项' : '新建事项',
      (demo ? '<div class="hint">新事项会放在「我的事项」，与示例分开保存。</div>' : '') +
        '<label class="field">事项名称<input id="title" maxlength="150" placeholder="例如，春季巡展提案" value="' +
        esc(p?.title) +
        '"></label>' +
        '<label class="field">私人备注 · 不共享给 agent<textarea id="note" maxlength="5000" placeholder="已经做到哪里，下次从哪里接着做？">' +
        esc(p?.note) +
        '</textarea></label>' +
        (!edit && connections.some((a) => a.future && a.active)
          ? '<label class="join"><input type="checkbox" id="allowAgents">允许已选的长期 agent 接续本件，私人备注不共享。</label>'
          : '') +
        '<div class="field">封面</div><div class="covers">' +
        [1, 2, 3, 4]
          .map(
            (n) =>
              '<label><input type="radio" aria-label="封面 ' +
              n +
              '" name="cover" value="' +
              n +
              '" ' +
              (c === n ? 'checked' : '') +
              '>' +
              art({ cover: n }) +
              '</label>',
          )
          .join('') +
        '</div>',
      btn('close', '取消') + btn(p ? 'commitEdit' : 'commitCreate', p ? '保存修改' : '创建事项', 'primary'),
    )
    q('#title').focus()
  }
  function search() {
    modal(
      '查找事项',
      '<input id="query" placeholder="搜索标题、进展、版本说明、文件名"><div id="result"></div>',
    )
    const box = q('#query')
    box.oninput = () => {
      const keyword = box.value.trim().toLowerCase()
      const matches = items().filter((p) =>
        [
          p.title,
          p.period,
          p.summary,
          p.note,
          ...(p.log || []).flatMap((l) => [l.result, l.proof, l.next]),
          ...(p.cards || []).map((c) => c.title),
          ...p.versions.flatMap((v) => [v.note, ...v.files.map((f) => f.name)]),
        ].some((s) =>
          String(s || '')
            .toLowerCase()
            .includes(keyword),
        ),
      )
      q('#result').innerHTML =
        matches
          .map((p) =>
            btn(
              'open:' + p.id,
              art(p) +
                '<span class="cut">' +
                esc(p.title) +
                '</span><span class="meta">' +
                (demo ? p.versions.length + ' 版' : when(p.updated)) +
                '</span>',
              'recent-item',
            ),
          )
          .join('') || '<p class="hint">未找到相符事项。</p>'
    }
    box.oninput()
    box.focus()
  }
  function handoff() {
    const p = current(),
      v = last(p)
    const shared = (p.log || []).filter((ev) => ev.shared)
    const text = [
      '事项　' + p.title + (p.period ? ' · ' + p.period : ''),
      '状态　' + (p.done ? '已完成' : '进行中'),
      p.summary ? '共享摘要　' + p.summary : '',
      demo && p.note ? '进展　' + p.note : '',
      ...shared
        .slice(-4)
        .map((x) =>
          [x.author + ' · ' + x.result, x.proof ? '依据　' + x.proof : '', x.next ? '下一步　' + x.next : '']
            .filter(Boolean)
            .join('\n'),
        ),
      v ? '上次留存　第 ' + v.number + ' 版 · ' + v.files.length + ' 份' : '',
      '仅作背景，未附文件。请核对最新原件后再继续。',
    ]
      .filter(Boolean)
      .join('\n')
    modal(
      '交接摘要',
      '<p class="hint">仅列出事项、共享进展和留存概况。私人备注、已隐藏的进展和版本说明不会带入。请核对后复制，修改只影响本次摘要。</p><textarea id="memo">' +
        esc(text) +
        '</textarea>' +
        (v ? '<button type="button" class="link" id="addNames">附上最近一版文件名</button>' : ''),
      btn('close', '关闭') + btn('copy', i('Copy', 16) + '复制文字', 'primary'),
    )
    if (v)
      q('#addNames').onclick = () => {
        q('#memo').value +=
          '\n' + v.files.map((f) => '· ' + f.name + (f.carried ? '（沿用）' : '')).join('\n')
        q('#addNames').disabled = true
        q('#addNames').textContent = '已附上文件名'
      }
  }
  async function run(fn) {
    if (busy) return
    busy = true
    document.body.classList.add('busy')
    if (q('#err')) q('#err').hidden = true
    try {
      await fn()
    } catch (e) {
      err(e)
    } finally {
      busy = false
      document.body.classList.remove('busy')
    }
  }
  document.addEventListener('click', (event) => {
    const button = event.target.closest('[data-do]')
    if (!button || busy) return
    const [a, key] = button.dataset.do.split(':'),
      p = current()
    if (['client', 'setup', 'testAgent', 'members', 'options', 'pause', 'forget', 'scope'].includes(a))
      return setup.handle(a, key, p)
    if (a === 'agents' && bridge && demo) {
      demo = false
      history = []
      id = ''
      route(a, '', 'files', false)
      refresh()
      return
    }
    if (menu.some((x) => x[0] === a)) return route(a)
    switch (a) {
      case 'switch':
        return bridge ? switchSpace(!demo) : about()
      case 'help':
        return about()
      case 'open':
        return open(key)
      case 'hist':
        return route('history', key)
      case 'files':
        return route('detail', id, 'files')
      case 'section':
        return route(key === 'history' ? 'history' : 'detail', id, key === 'history' ? 'files' : key)
      case 'refresh':
        return refresh(true)
      case 'collapse':
        return q('#app').classList.toggle('compact')
      case 'back':
        return route(...history.pop(), false)
      case 'close':
        return panel.close()
      case 'search':
        return search()
      case 'edit':
        return create(true)
      case 'create':
        return create()
      case 'save':
        return save(p.id)
      case 'restore':
        return restore(p.id, key)
      case 'handoff':
        return handoff()
      case 'copy':
        return run(async () => {
          const text = q('#memo').value
          if (bridge) await ask('copy', { text })
          else {
            q('#memo').select()
            if (!document.execCommand('copy')) throw Error('请选择文字手动复制。')
          }
          panel.close()
          flash('已复制摘要，未发送。')
        })
      case 'revealWork':
        return run(() => ask('revealWork', { id: p.id }))
      case 'toggle':
        return run(async () => {
          await ask('edit', { id: p.id, done: !p.done })
          render()
          flash(p.done ? '已重新打开。' : '已标记完成，留存不变。')
        })
      case 'commitCreate':
      case 'commitEdit':
        return run(async () => {
          const title = q('#title').value.trim()
          if (!title) throw Error('请填写事项名称。')
          const payload = {
            title,
            note: q('#note').value.trim(),
            cover: +q('input[name="cover"]:checked').value,
          }
          if (q('#allowAgents')) payload.allowAgents = q('#allowAgents').checked
          const edit = a === 'commitEdit'
          const r = await ask(edit ? 'edit' : 'create', edit ? { ...payload, id: p.id } : payload)
          panel.close()
          demo = false
          history = []
          page = 'detail'
          id = r.id
          if (!edit) tab = 'trail'
          render()
          flash(edit ? '已保存修改。' : '已创建。可以记录进展或选择参与的 agent。')
        })
      default:
        return workspace.handle(a, key, p)
    }
  })
  panel.addEventListener('close', () => {
    if (!panel.open) {
      panel.replaceChildren()
      if (bridge) bridge.postMessage({ action: 'clearSelection', args: {} }).catch(() => {})
    }
  })
  panel.addEventListener('cancel', (e) => {
    if (busy) e.preventDefault()
  })
  document.addEventListener('keydown', (e) => {
    if (busy) return
    if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k' && !panel.open) {
      e.preventDefault()
      search()
    }
    if (e.key === 'Enter' && e.target.id === 'query') q('#result button')?.click()
  })
  const api = {
    setup: () => setup.begin(),
    demoFinish: (yes) => {
      samples = demoData(yes)
    },
    select: (s) => {
      id = s
    },
    q,
    view,
    panel,
    esc,
    i,
    btn,
    ask,
    flash,
    modal,
    route,
    open,
    render,
    current,
    run,
    last,
    rows,
    sz,
    when,
    about,
    items,
    art,
    create,
    switchSpace,
    refresh,
    get bridge() {
      return !!bridge
    },
    get demo() {
      return demo
    },
    get agents() {
      return connections
    },
    get preset() {
      return preset
    },
    get mine() {
      return mine
    },
    local() {
      demo = false
      history = []
    },
  }
  const setup = window.traceSetup(api),
    workspace = window.traceWorkspace(api),
    filesPanel = window.traceFiles(api)
  async function start() {
    if (bridge) {
      try {
        const init = await ask('list')
        preset = init.preset || ''
        demo = !mine.length && !connections.length
      } catch (e) {
        view.textContent = '本机资料未加载。' + (e.message || String(e))
        return
      }
      setInterval(() => {
        if (document.visibilityState === 'visible') refresh()
      }, 12000)
      window.addEventListener('focus', () => refresh())
    }
    route('home', '', 'files', false)
    if (preset) {
      if (connections.length) {
        demo = false
        route('agents', '', 'files', false)
      } else setup.begin(preset)
    }
  }
  start().catch(err)
})()
