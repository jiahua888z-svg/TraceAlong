'use strict'
window.traceWorkspace = function (ui) {
  const {
    q,
    view,
    esc: e,
    i,
    btn: b,
    ask,
    flash,
    modal,
    route,
    render,
    run,
    last,
    sz,
    when,
    items,
    panel,
  } = ui
  const roles = { read: '只读', write: '可记进展', team: '可协作' }
  const kinds = { habit: '习惯', knowledge: '知识', skill: '技能说明' }
  const watchStates = {
    same: '与最新留存一致',
    changed: '原件已变动',
    missing: '原件找不到',
    failed: '检查失败',
    limit: '已到上限',
    protected: '已备份',
    unbound: '未关联原件',
    paused: '已暂停',
  }
  const pages = {
    protect: ['原件保护', '备份与交付分开保存，只有你选中的文件才会检查。'],
    context: ['资料卡', '按事项记录习惯、知识和技能用法。新卡默认私有，分享前可逐一选择接收者。'],
    access: ['单项授权', '普通工作自动沿用长期入口。只在需要例外时调整这里。'],
    team: ['项目协作', '查看 agent 登记的分工、文件和字段。重叠时先协调，再动手。'],
    storage: ['数据管理', '每件事单独导出与恢复。已收起的事项仍保存在本机。'],
  }
  const done = () => b('close', '关闭')
  const ok = (id, text) => '<button type="button" id="' + id + '" class="primary">' + text + '</button>'
  const hint = (s) => '<p class="hint">' + s + '</p>'
  const area = (label, id, text = '', max = 800) =>
    '<label class="field">' +
    label +
    '<textarea maxlength="' +
    max +
    '" id="' +
    id +
    '">' +
    e(text) +
    '</textarea></label>'
  const line = (label, id, text = '', max = 100) =>
    '<label class="field">' +
    label +
    '<input maxlength="' +
    max +
    '" id="' +
    id +
    '" value="' +
    e(text) +
    '"></label>'
  const group = (title, html) => '<div class="wgroup"><h3>' + title + '</h3>' + html + '</div>'
  const date = (s) => (s ? when(s, true) : '还没有')
  function real() {
    ui.switchSpace(false)
  }
  function draw(page, p) {
    const [label, desc] = pages[page]
    let body = '',
      actions = ''
    if (ui.demo) {
      actions = ui.bridge ? b('switch', '我的事项', 'primary') : b('help', '了解试用版', 'minor')
      body = example(page)
    } else if (page !== 'storage' && !p) {
      body = '<div class="empty">请先新建事项，或者从数据管理导入已有资料。</div>'
      actions = b('create', '新建事项', 'primary')
    } else if (page === 'context') {
      body = cards(p)
      actions = b('card', i('Plus', 16) + '新增资料卡', 'primary')
    } else if (page === 'access') {
      body = access(p)
      actions = b('members', '调整长期名单', 'primary') + b('grant', '仅接这件事')
    } else if (page === 'team') {
      body = team(p)
      actions =
        b('agents', '管理 agent') +
        (!p.done && p.grants.some((g) => g.role === 'team')
          ? b('assign', i('Plus', 16) + '分配任务', 'primary')
          : '')
    } else if (page === 'protect') {
      body = protection(p)
      actions =
        (p.watches.length ? b('scan', i('RefreshCw', 16) + '立即检查') : '') +
        b('watch', i('Plus', 16) + '选择原件', 'primary')
    } else if (page === 'storage') {
      body = data()
      actions = b('legacy', '迁入 0.1 资料') + b('import', i('FolderInput', 17) + '导入事项', 'primary')
    }
    view.innerHTML =
      '<section class="workspace"><div class="spaced w-title"><div><h1>' +
      label +
      '</h1><p>' +
      desc +
      '</p></div><div class="flex">' +
      actions +
      '</div></div>' +
      body +
      '</section>'
  }
  function example(page) {
    const p = ui.current(),
      spring = p?.id === 'spring'
    const story = {
      protect: [
        '原件备份和交付历史',
        '选择原件后，应用运行期间约每分钟检查一次。同一份表格今天即使改了三次，也不会自动替换昨天交付的那一批。',
      ],
      context: ['习惯 · 提案交付前', '提案和阅读版要使用同一批预算。只给负责核对的 agent 看这条要求。'],
      access: [
        '按事项接力',
        '一位 agent 写下本次调整的原因，另一位 agent 读取经授权的进展。两者都不能通过此入口读取原件正文。',
      ],
      team: [
        '避免同时修改同一份材料',
        'agent A 登记“运输预算.xlsx”和字段“运输费”，agent B 提交提案前可以检查该字段是否仍有人在改。',
      ],
      storage: [
        '独立的本机资料目录',
        '在「我的事项」中可导出全套历史和原件备份。导入后默认断开所有 agent 和原件位置。',
      ],
    }[page]
    return (
      '<div class="example-block"><div><span class="badge">功能说明 · 示例空间</span><h2>' +
      story[0] +
      '</h2><p>' +
      story[1] +
      '</p>' +
      (ui.bridge
        ? b('create', '新建自己的事项', 'primary')
        : hint('在 Mac 应用内可以使用这些功能。网页预览不会访问本机资料。')) +
      '</div><span class="art c' +
      (spring ? 1 : p?.cover || 1) +
      '"></span></div>'
    )
  }
  function cards(p) {
    if (!p.cards.length)
      return group(
        '还没有资料卡',
        hint('把常用的判断依据、选稿原则或操作步骤写在这里。内容只作参考，不会自动安装或执行脚本。'),
      )
    return Object.entries(kinds)
      .map(([key, name]) => {
        const a = p.cards.filter((c) => c.kind === key)
        if (!a.length) return ''
        return group(
          name + '　' + a.length,
          a
            .map((c) => {
              const names = p.grants.filter((g) => c.audiences.includes(g.id)).map((g) => g.name)
              return (
                '<div class="witem"><div class="spaced"><b>' +
                e(c.title) +
                '</b><div class="flex">' +
                b('card:' + c.id, '编辑共享', 'link') +
                b('removeCard:' + c.id, '移除', 'link') +
                '</div></div><p class="bodytext">' +
                e(c.text) +
                '</p><small>' +
                e(names.length ? '可见 · ' + names.join('、') : '仅本人') +
                '　/　' +
                date(c.updated) +
                '</small></div>'
              )
            })
            .join(''),
        )
      })
      .join('')
  }
  function access(p) {
    return (
      '<div class="witem"><div class="spaced"><b>给 agent 的共享摘要</b>' +
      b('share', '编辑摘要', 'link red') +
      '</div><p class="bodytext">' +
      e(p.summary || '还没有共享摘要。私人备注不会自动带入。') +
      '</p><small>适用于这件事的全部有效入口。agent 进展从「工作记录」单独隐藏。</small></div>' +
      group(
        '已启用的入口　' + p.grants.length,
        p.grants
          .map(
            (g) =>
              '<div class="witem"><div class="spaced"><div><b>' +
              e(g.name) +
              '</b>　<span class="badge">' +
              roles[g.role] +
              '</span></div><div class="flex">' +
              b('previewGrant:' + g.id, '看共享范围', 'link') +
              (p.memberIDs?.includes(g.id)
                ? b('members', '调整名单', 'link red')
                : b('revoke:' + g.id, '撤销', 'link red')) +
              '</div></div>' +
              '<div class="receipts"><div><small>最近成功读取</small><p>' +
              date(g.lastRead) +
              '</p></div><div><small>最近成功写入</small><p>' +
              date(g.lastWrite) +
              '</p></div><div><small>最近调用</small><p>' +
              e(g.lastTool || '未连接') +
              '</p></div></div></div>',
          )
          .join('') ||
          hint('未开放给 agent。可在「我的 agent」建立长期入口，在这里选择是否允许旧事项接续。'),
      ) +
      group(
        '接力方式',
        hint(
          '普通工作从已授权的 agent 进展接续。必要时可补一段共享摘要。连接后让 agent 调用 trace_resume。每次完成有依据的工作时，可写 agent 调用 trace_checkpoint；下个 agent 再次读取即可接续。应用不会在后台读取聊天。',
        ) + b('guide', '查看接入与试用说明'),
      )
    )
  }
  function previewGrant(p, g) {
    const logs = p.log.filter((x) => x.shared)
    const cards = p.cards.filter((c) => c.audiences.includes(g.id))
    const v = last(p)
    return (
      '<div class="sharebox"><p><b>可见的事项</b>　' +
      e(p.title) +
      ' · 第 ' +
      p.round +
      ' 轮 · ' +
      p.versions.length +
      ' 版</p><p>共享摘要　' +
      e(p.summary || '无') +
      '</p>' +
      '<p>每个入口均可查看状态、修订号、批次计数和最新留存时间、数量，读取同一事项所有可见的 agent 进展。授权后新增的此类进展也可见。</p>' +
      (g.filenames
        ? '<p>允许读取最新一批文件名、沿用情况和待核对文件名。' +
          e(v?.files.map((f) => f.name).join('、') || '暂无文件') +
          '</p>'
        : '<p>不提供留存文件清单。</p>') +
      (g.role === 'team'
        ? '<p class="red">可登记和读取协作分工，包含 agent 别名、主动声明的相对文件名、字段和交回说明。</p>'
        : '') +
      '<details><summary>共享进展　' +
      logs.length +
      '</summary>' +
      logs.map((l) => '<p>' + e([l.author, l.result, l.proof, l.next].join('　')) + '</p>').join('') +
      '</details>' +
      '<details><summary>资料卡　' +
      cards.length +
      '</summary>' +
      cards.map((c) => '<p>' + e(c.title) + '<br>' + e(c.text) + '</p>').join('') +
      '</details></div>'
    )
  }
  function team(p) {
    const active = (j) => j.state === 'active' && Date.now() / 1000 < j.expires
    function block(task) {
      const status = active(task)
        ? '占用至 ' +
          new Date(task.expires * 1000).toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit' })
        : { finished: '已交回', released: '已解除' }[task.state] || '已过期'
      return (
        '<div class="witem"><div class="spaced"><b>' +
        e(task.title) +
        '</b><span class="badge">' +
        status +
        '</span></div><p>' +
        e(task.author) +
        '　·　' +
        date(task.updated) +
        '</p>' +
        [
          ['文件', task.files],
          ['修改字段', task.writes],
          ['引用字段', task.uses],
          ['依赖分工', task.after.map((id) => p.jobs.find((j) => j.id === id)?.title || id)],
        ]
          .filter((x) => x[1].length)
          .map(([name, items]) => '<p class="dim">' + name + '　' + e(items.join('、')) + '</p>')
          .join('') +
        (task.message ? '<p>' + e(task.message) + '</p>' : '') +
        (active(task) ? b('endJob:' + task.id, '解除此分工', 'link red') : '') +
        '</div>'
      )
    }
    return (
      group(
        '正在处理',
        p.jobs.filter(active).map(block).join('') ||
          hint(
            '暂无进行中的分工。先在「我的 agent」选择可协作角色并为此事项授权，再由你分配任务，或由 agent 先登记计划。',
          ),
      ) +
      group(
        '最近记录',
        [...p.jobs]
          .reverse()
          .filter((j) => !active(j))
          .map(block)
          .join('') || hint('已交回、解除或过期的分工会显示在这里。'),
      ) +
      hint(
        '分工有效期 30 分钟，可以复核续期。检查基于 agent 声明的文件名与字段，不能锁定外部编辑器，也不代表允许修改或发布。',
      )
    )
  }
  function protection(p) {
    return (
      '<div class="hint">应用运行时约每分钟检查一次。每份原件最多 256 MB，每段上限为 30 次或 2 GB，达到上限后停止新增，不自动删除。只选已下载的本机文件。</div>' +
      (p.watches
        .map(
          (w) =>
            '<div class="witem"><div class="spaced"><b>' +
            e(w.name) +
            '</b><span class="badge">' +
            (w.bound ? (w.enabled ? watchStates[w.state] || '待检查' : '已暂停') : '未关联原件') +
            '</span></div>' +
            '<p class="dim">最近确认状态　' +
            date(w.checked) +
            '　·　备份 ' +
            w.shots.length +
            ' 份</p>' +
            (w.state === 'limit' && w.enabled
              ? b('continueWatch:' + w.id, '保留旧备份，开始下一段', 'minor')
              : '') +
            (w.bound
              ? '<div class="flex quick">' +
                b('watchMode:' + w.id, w.enabled ? '暂停保护' : '继续保护', 'link red') +
                b('reveal:' + w.id, '在访达中显示', 'link') +
                b('unbind:' + w.id, '解除关联', 'link') +
                '</div>'
              : hint('备份仍保留。如需恢复保护，请重新选择同名文件。')) +
            '<details><summary>查看原件备份</summary>' +
            [...w.shots]
              .reverse()
              .map(
                (s) =>
                  '<div class="spaced shotrow"><span>' +
                  date(s.date) +
                  '　' +
                  sz(s.size) +
                  '</span>' +
                  b('recover:' + w.id + '_' + s.number, '另存副本', 'link') +
                  '</div>',
              )
              .join('') +
            '</details></div>',
        )
        .join('') ||
        group(
          '还没有受保护的原件',
          hint(
            '应用不会自动遍历文件夹。选择具体原件后，程序在此路径检查保存后的变化。更换文件或移动原件时，请暂停并重新关联。保护与留版请使用同名且相同用途的文件。',
          ),
        )) +
      hint('没有运行时不会捕获中间修改。已完成事项不会自动停止保护，如需停止可以暂停、解除关联或收起事项。')
    )
  }
  function data() {
    return (
      group(
        '本机事项 · ' + items().length,
        items()
          .map(
            (p) =>
              '<div class="witem spaced"><div><b>' +
              e(p.title) +
              '</b><p class="dim">' +
              p.versions.length +
              ' 版留存　·　' +
              p.watches.length +
              ' 份原件</p></div><div class="flex">' +
              b('verify:' + p.id, '校验', 'link') +
              b('export:' + p.id, '导出') +
              b('archive:' + p.id, '收起', 'link') +
              '</div></div>',
          )
          .join('') || hint('还没有本机事项。'),
      ) +
      group(
        '已收起',
        ui.mine
          .filter((p) => p.archived)
          .map(
            (p) =>
              '<div class="witem spaced"><b>' +
              e(p.title) +
              '</b><div class="flex">' +
              b('export:' + p.id, '导出', 'link') +
              b('archive:' + p.id, '移回事项') +
              '</div></div>',
          )
          .join('') || hint('收起后保留历史，撤销全部 agent 入口，暂停原件保护。'),
      ) +
      group(
        '本地资料',
        hint(
          '本机目录　~/Library/Application Support/TraceAlongSpace。未单独加密，请把重要资料另行备份。导出包可在另一台 Mac 上导入。导入不会覆盖同名事项，也不会启用任何 agent 入口或监视路径。',
        ),
      )
    )
  }
  function command(title, html, label, handler) {
    modal(title, html, b('close', '取消') + ok('agree', label))
    q('#agree').onclick = () => run(handler)
  }
  function result(msg) {
    panel.close()
    render()
    flash(msg)
  }
  function submit(title, html, label, action, args, msg) {
    command(title, html, label, async () => {
      await ask(action, typeof args === 'function' ? args() : args)
      result(msg)
    })
  }
  function restore(uid, n) {
    if (ui.demo) return flash('虚构示例没有真实附件。请在「我的事项」中另存。')
    return run(async () => {
      const r = await ask('restore', { id: uid, number: Number(n) })
      if (!r.cancelled) flash('已在新文件夹另存第 ' + n + ' 版和清单。')
    })
  }
  function showConfig(r) {
    const name = 'tracealong_' + r.grant.slice(0, 8).toLowerCase()
    const json = JSON.stringify(
      { mcpServers: { [name]: { command: r.command, env: { TRACEALONG_TOKEN: r.token } } } },
      null,
      2,
    )
    const toml =
      '[mcp_servers.' +
      name +
      ']\ncommand = ' +
      JSON.stringify(r.command) +
      '\n[mcp_servers.' +
      name +
      '.env]\nTRACEALONG_TOKEN = ' +
      JSON.stringify(r.token)
    modal(
      '专用配置 · 仅显示本次',
      '<p class="hint">配置包含访问密钥，只交给受信任的本机客户端。请合并到已有配置，不要覆盖其他入口。如果不再使用，请在这里撤销授权。</p>' +
        '<label class="field">配置格式<select id="format"><option>通用 JSON</option><option>Codex TOML</option></select></label><textarea id="config" class="codebox" readonly spellcheck="false"></textarea>' +
        '<p class="dim">未修改客户端设置。复制内容可能被剪贴板同步。若移动应用，请同步更新 command 路径。</p>',
      done() + ok('copyConfig', '复制专用配置'),
    )
    const set = () => (q('#config').value = q('#format').selectedIndex ? toml : json)
    q('#format').onchange = set
    set()
    q('#copyConfig').onclick = () =>
      run(async () => {
        await ask('copy', { text: q('#config').value })
        q('#copyConfig').textContent = '已复制'
      })
  }
  function handle(action, key, p) {
    const target = ui.mine.find((x) => x.id === key)
    if (action === 'practice' && ui.bridge)
      return run(async () => {
        const r = await ask('practice')
        if (!r.cancelled) flash('已另存三批虚构材料与说明，未创建真实事项。')
      })
    if (action === 'guide')
      return modal(
        '如何接入 agent',
        hint('每个客户端各建一个入口。把专用配置合并到其本地 MCP 设置，重新载入。不要把密钥发给模型。') +
          '<p>先让它调用 trace_resume 读回当前事项，确认别名对应的最近读取时间。再给可写入口一项无敏感内容的试验，请它调用 trace_checkpoint，另一入口刷新后应可查到。</p>' +
          hint(
            '工作进展与文件留存分开。技能说明只作资料，不会运行代码；agent 是否主动记录，仍取决于客户端的规则与调用。',
          ),
        done(),
      )
    if (!ui.bridge || ui.demo) return ui.about()
    const id = p?.id
    switch (action) {
      case 'record':
        return submit(
          '补充工作记录',
          area('进展', 'result') +
            area('依据', 'proof') +
            area('下一步', 'next') +
            hint('本条记录仅本人可见。'),
          '保存记录',
          'record',
          () => ({ id, result: q('#result').value, proof: q('#proof').value, next: q('#next').value }),
          '已记录，当前留存版本不变。',
        )
      case 'hideEvent':
        return submit(
          '停止共享这条进展？',
          hint('本机保留记录，无法收回 agent 已读取的文字。'),
          '停止共享',
          'hideEvent',
          { id, event: key },
          '已从 agent 历史隐藏。',
        )
      case 'card': {
        const c = p.cards.find((x) => x.id === key)
        // Reading is performed by the local file picker only. Never run the selected file.
        queueMicrotask(() => {
          const pick = q('#importText')
          if (!pick) return
          pick.onclick = () =>
            run(async () => {
              const response = await ask('readCard')
              if (response.cancelled) return
              const title = q('#cardName'),
                body = q('#body')
              if (body.value.trim()) throw Error('为避免覆盖，先新增空白资料卡再读取文本。')
              if (response.skill) q('#kind').value = 'skill'
              else q('#kind').value = 'knowledge'
              if (!title.value.trim()) title.value = response.title
              body.value = response.content
              flash('已读取文本。请删减敏感内容，再决定是否保存与共享。')
            })
        })
        return submit(
          c ? '编辑资料卡' : '添加资料卡',
          '<label class="field">类型<select id="kind">' +
            Object.entries(kinds)
              .map(
                ([k, n]) =>
                  '<option value="' + k + '" ' + (k === c?.kind ? 'selected' : '') + '>' + n + '</option>',
              )
              .join('') +
            '</select></label>' +
            line('标题', 'cardName', c?.title) +
            (!c
              ? '<button class="link" type="button" id="importText">从 .md 或 .txt 读取正文</button>'
              : '') +
            area('内容 · 仅作参考，不执行脚本', 'body', c?.text, 12000) +
            '<b>可见的 agent</b>' +
            p.grants
              .map(
                (g) =>
                  '<label class="flex field"><input type="checkbox" name="to" value="' +
                  e(g.id) +
                  '" ' +
                  (c?.audiences.includes(g.id) ? 'checked' : '') +
                  '>' +
                  e(g.name) +
                  '</label>',
              )
              .join('') +
            hint('不勾选时只保存在本人资料中。新增入口不会自动获得可见权。'),
          '保存资料卡',
          'card',
          () => ({
            id,
            ...(c ? { card: c.id } : {}),
            title: q('#cardName').value,
            kind: q('#kind').value,
            text: q('#body').value,
            audiences: [...panel.querySelectorAll('input[name=to]:checked')].map((x) => x.value),
          }),
          '资料卡已保存。',
        )
      }
      case 'removeCard':
        return submit(
          '移除这条资料卡？',
          hint('将从本机资料卡中删除此内容，并停止通过此入口共享。旧导出和已复制的内容不受影响。'),
          '确定移除',
          'removeCard',
          { id, card: key },
          '已移除资料卡。',
        )
      case 'share':
        return submit(
          '编辑共享摘要',
          area('本事项所有有效 agent 可见', 'shared', p.summary, 3000) +
            hint('不包含本人进展备注。清空并保存可停止提供此摘要。'),
          '确认保存',
          'share',
          () => ({ id, summary: q('#shared').value }),
          '共享摘要已更新。',
        )
      case 'grant': {
        command(
          '添加 agent · ' + p.title,
          line('agent 别名', 'agentName', '', 40) +
            '<label class="field">允许的操作<select id="role"><option value="read">只读共享内容</option><option value="write">可追加共享进展</option><option value="team">可记进展并参与分工</option></select></label>' +
            '<label class="flex"><input id="filenames" type="checkbox">额外分享最新留存的文件名与待核对状态</label><div id="scope"></div>' +
            '<label class="flex confirm"><input id="consent" type="checkbox">我已核对共享范围，知道外部客户端可能将信息传给模型。</label>',
          '生成专用配置',
          async () => {
            const r = await ask('grant', {
              id,
              name: q('#agentName').value,
              role: q('#role').value,
              filenames: q('#filenames').checked,
              confirm: q('#consent').checked,
            })
            render()
            showConfig(r)
          },
        )
        function redraw() {
          q('#scope').innerHTML = previewGrant(p, {
            role: q('#role').value,
            filenames: q('#filenames').checked,
          })
          q('#consent').checked = false
          q('#agree').disabled = true
        }
        q('#role').onchange = q('#filenames').onchange = redraw
        q('#consent').onchange = () => (q('#agree').disabled = !q('#consent').checked)
        redraw()
        return
      }
      case 'previewGrant':
        return modal(
          '共享范围',
          previewGrant(
            p,
            p.grants.find((g) => g.id === key),
          ),
          done(),
        )
      case 'revoke':
        return submit(
          '撤销此入口？',
          hint('将阻止该密钥继续读写，同时解除它的未交回分工。已经传给客户端的内容无法收回。'),
          '撤销入口',
          'revoke',
          { id, grant: key },
          '已撤销，本人的文件和记录保留。',
        )
      case 'assign': {
        const agents = p.grants.filter((g) => g.role === 'team')
        const finished = p.jobs.filter((x) => x.state === 'finished')
        const choose = (name, data, caption) =>
          '<label class="field">' +
          caption +
          '<select id="' +
          name +
          '">' +
          data
            .map(([value, title]) => '<option value="' + e(value) + '">' + e(title) + '</option>')
            .join('') +
          '</select></label>'
        const template =
          choose(
            'assignee',
            agents.map((g) => [g.id, g.name]),
            '接手的 agent',
          ) +
          line('任务标题', 'taskName', '', 120) +
          line('要改的文件名（相对路径，逗号分隔）', 'fileNames', '', 500) +
          line('写入字段（逗号分隔）', 'fields', '', 500) +
          line('引用字段（逗号分隔）', 'uses', '', 500) +
          (finished.length
            ? choose(
                'depends',
                [['', '无需前置记录'], ...finished.map((j) => [j.id, j.title])],
                '承接已交回的任务',
              )
            : '') +
          hint(
            '这些声明对该事项所有协作入口可见。有效期 30 分钟。可以让 agent 调用 trace_assignments 查看分工，不会自动向客户端发消息。',
          )
        const values = (k) =>
          q(k)
            .value.split(/[,，]/)
            .map((s) => s.trim())
            .filter(Boolean)
        return submit(
          '分配任务',
          template,
          '检查并登记',
          'assign',
          () => ({
            id,
            grant: q('#assignee').value,
            title: q('#taskName').value,
            files: values('#fileNames'),
            writes: values('#fields'),
            uses: values('#uses'),
            after: q('#depends')?.value ? [q('#depends').value] : [],
          }),
          '已登记分工。',
        )
      }
      case 'endJob':
        return submit(
          '解除这项分工？',
          hint('解除后其他 agent 可以重新登记。外部编辑器不会因本操作停止写入。'),
          '解除分工',
          'endJob',
          { id, job: key },
          '已解除分工。',
        )
      case 'watch':
        return command(
          '保护选定原件',
          hint(
            '同名原件会与本事项的留存对照。请选择同一用途的普通本机文件，避免选择同步盘。只记录你选择的位置。重新保存到同一路径的新内容也会备份。',
          ) + hint('立即保存第一份副本。上限为每份原件 30 版或 2 GB。之后可暂停、解除关联或单独恢复。'),
          '选择文件并启用',
          async () => {
            const f = await ask('pick')
            if (f.cancelled) return
            await ask('watch', { id, tokens: f.files.map((x) => x.token) })
            result('已启用原件保护并核验首批副本。')
          },
        )
      case 'continueWatch':
        return submit(
          '开始下一段保护？',
          hint(
            '已有备份都将保留。接下来可额外保存 30 次或 2 GB，达到任一上限后再次停止新增。不会清理磁盘空间。',
          ),
          '保留并继续',
          'continueWatch',
          { id, watch: key, acknowledge: true },
          '已保留上段备份，并启动新一段保护。',
        )
      case 'watchMode':
      case 'scan':
      case 'reveal':
        return run(async () => {
          await ask(action, { id, watch: key || '' })
          render()
          if (action === 'scan') flash('已检查启用保护的原件，请查看逐项状态。')
        })
      case 'recover':
        return run(async () => {
          const [watch, num] = key.split('_')
          const res = await ask('recover', { id, watch, number: Number(num) })
          if (!res.cancelled) flash('已核验并另存备份。')
        })
      case 'unbind':
        return submit(
          '解除原件关联？',
          hint('将移除位置并停止读取。已有备份仍可另存。'),
          '解除关联',
          'unbind',
          { id, watch: key },
          '已解除关联。',
        )
      case 'verify':
        return run(async () => {
          const r = await ask('verify', { id: key })
          flash('校验完成，已核对 ' + r.verified + ' 份文件副本。')
        })
      case 'archive':
        return submit(
          target.archived ? '移回这件事？' : '收起这件事？',
          hint(
            target.archived
              ? '不会自动恢复 agent 权限和原件监视。'
              : '保留文件与记录，同时撤销全部 agent 入口、解除分工并暂停原件保护。',
          ),
          '确认',
          'archive',
          { id: key },
          '事项状态已更新。',
        )
      case 'export':
        return command(
          '导出完整事项',
          hint(
            '将把「' +
              e(target.title) +
              '」的所有版本、原件备份、私人记录、agent 进展、资料卡复制到所选目录。未加密，请选安全的本机或外接磁盘。不要直接交给他人。',
          ) + hint('不带入 agent 密钥、共享设置、分工列表和原件监视路径。记录正文中手写的信息会保留。'),
          '选择导出位置',
          async () => {
            const r = await ask('export', { id: key })
            if (!r.cancelled) result('已核验并导出独立资料包。')
          },
        )
      case 'legacy':
      case 'import':
        return command(
          action === 'legacy' ? '迁入 0.1.0 资料' : '导入独立资料包',
          hint(
            action === 'legacy'
              ? '请先退出旧版本。选中本人目录下 Library/Application Support/TraceAlong，只读复制整库。'
              : '请仅选择自己信任的完整资料包文件夹。文件哈希用于检查内容一致性，不证明来源可信。',
          ) + hint('新建独立副本，不覆盖现有事项。导入的 agent 入口与原件保护均不会启用。'),
          '选择文件夹',
          async () => {
            const r = await ask(action, {})
            if (!r.cancelled) {
              panel.close()
              route('detail', r.id)
              flash('已导入 ' + r.count + ' 件。')
            }
          },
        )
    }
  }
  return { draw, handle, restore }
}
