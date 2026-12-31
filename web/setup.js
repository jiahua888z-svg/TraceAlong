'use strict'
window.traceSetup = function (ui) {
  const { view, q, esc: e, i, btn: b, ask, run, modal, panel, flash, route, when } = ui
  const clients = {
    codex: 'Codex',
    claude: 'Claude Code',
    workbuddy: 'WorkBuddy',
    cursor: 'Cursor',
    mcp: '其他 MCP 客户端',
  }
  const kinds = {
    codex: 'MCP 与常驻规则',
    claude: '技能与常驻规则',
    workbuddy: '本机技能',
    cursor: '本机技能',
    mcp: '手动合并配置',
  }
  const levels = { read: '只读', write: '读写进展', team: '读写与分工' }
  const roots = {
    work: ['工作稿', '为新工作开独立子目录。仅留存 agent 明确提交的成品，不扫描整个目录。', 'FolderOpen'],
    knowledge: [
      '知识库',
      '按需检索 Markdown 和纯文本。允许将相关标题、相对位置和片段交给所选 agent。',
      'Library',
    ],
    skills: ['技能库', '只检索 SKILL.md 说明，不执行脚本，不替换技能原件。', 'Blocks'],
  }
  let draft = null
  function dialogButton(id, name) {
    return '<button type="button" class="primary" id="' + id + '">' + name + '</button>'
  }
  function begin(preset, agent) {
    const chosen = agent ? [agent.client] : clients[preset] ? [preset] : []
    draft = {
      selected: chosen,
      editing: agent?.id,
      step: 0,
      name: agent?.name || '',
      preferences: agent?.preferences || '',
      future: agent?.future ?? true,
      role: agent?.role || 'write',
      filenames: agent?.filenames ?? false,
      paths: {},
    }
    for (const k of Object.keys(roots)) if (agent?.[k]) draft.paths[k] = { ref: 'keep', display: agent[k] }
    show()
  }
  function stepper(d) {
    return (
      '<div class="guideSteps">' +
      ['选择 agent', '选择目录', '核对范围']
        .map(
          (k, j) =>
            '<span class="' +
            (d.step === j ? 'selected' : d.step > j ? 'past' : '') +
            '"><strong>0' +
            (j + 1) +
            '</strong>' +
            k +
            '</span>',
        )
        .join('') +
      '</div>'
    )
  }
  function show() {
    const d = draft
    if (!d) return
    const names = d.selected.map((k) => clients[k])
    let body = ''
    if (d.step === 0) {
      body =
        '<h2>你平时用哪些 agent？</h2><p>可以多选。每个 agent 都有自己的入口，以后做新工作不用重新接入。</p><div class="choose-agents">' +
        Object.entries(clients)
          .map(
            ([k, v]) =>
              '<label><input type="checkbox" value="' +
              k +
              '" ' +
              (d.selected.includes(k) ? 'checked ' : '') +
              (d.editing ? 'disabled' : '') +
              '><span><b>' +
              v +
              '</b><small>' +
              kinds[k] +
              '</small></span></label>',
          )
          .join('') +
        '</div><label class="field" id="alias-box">显示名（可选）<input id="alias" value="' +
        e(d.name) +
        '" maxlength="40" placeholder="例如，写作 agent"></label>'
    } else if (d.step === 1) {
      body =
        '<h2>平时的资料放在哪里？</h2><p>全部可跳过。只接进展也能用，不需要迁移文件。</p><div class="folders">' +
        Object.entries(roots)
          .map(([k, [label, text, icon]]) => {
            const picked = d.paths[k]
            return (
              '<div class="one-dir">' +
              i(icon, 20) +
              '<div><b>' +
              label +
              '</b><p>' +
              text +
              '</p>' +
              (picked ? '<div class="picked">' + e(picked.display) + '</div>' : '') +
              '</div><div class="flex"><button type="button" data-folder="' +
              k +
              '" class="minor">' +
              (picked ? '更换' : '选择目录') +
              '</button>' +
              (picked
                ? '<button aria-label="移除目录" type="button" data-reset="' +
                  k +
                  '" class="iconbtn">' +
                  i('X', 16) +
                  '</button>'
                : '') +
              '</div></div>'
            )
          })
          .join('') +
        '</div><label class="field">通用习惯（可选）<textarea id="habits" maxlength="3000" placeholder="例如：先给结论，交付时附可打开的文件。">' +
        e(d.preferences) +
        '</textarea></label>'
    } else {
      body =
        '<h2>确认一次，日常在 agent 里继续。</h2><p>以下授权适用于 ' +
        e(names.join('、')) +
        '。可以随时暂停、调整或撤销。</p><div class="scope-list">' +
        Object.entries(roots)
          .filter(([k]) => d.paths[k])
          .map(([k, [label]]) => '<div><b>' + label + '</b><span>' + e(d.paths[k].display) + '</span></div>')
          .join('') +
        (d.preferences ? '<div><b>习惯</b><span>' + e(d.preferences) + '</span></div>' : '') +
        '</div>' +
        '<label class="field">权限<select id="role2">' +
        Object.entries(levels)
          .map(
            ([k, v]) =>
              '<option value="' + k + '" ' + (d.role === k ? 'selected' : '') + '>' + v + '</option>',
          )
          .join('') +
        '</select></label>' +
        '<label class="join"><input id="future" type="checkbox" ' +
        (d.future ? 'checked' : '') +
        '>接续此后新建的普通工作，和同样开启此项的 agent 共享进展。旧事项和私人备注不会自动开放。</label>' +
        (d.paths.work
          ? '<p class="join">选择工作稿后会提供对应工作目录路径和最新成品文件名。可写入口可按文件名自动留版。索引和副本独立保存在本机。</p>'
          : '<label class="join"><input id="filenames2" type="checkbox" ' +
            (d.filenames ? 'checked' : '') +
            '>另允许读取最新留存文件名</label>') +
        '<label class="join caution"><input id="approve" type="checkbox">我已确认这些范围。外部客户端可能将相关内容交给模型。共享目录会跳过常见敏感项，但不能保证识别所有隐私信息。</label>'
    }
    const title = d.editing ? '调整长期入口' : '首次接入'
    modal(
      title,
      stepper(d) + '<section class="setup-body">' + body + '</section>',
      '<button type="button" id="before" class="minor">' +
        (d.step ? '上一步' : '稍后再说') +
        '</button>' +
        dialogButton(
          'forward',
          d.step === 2
            ? ui.bridge
              ? d.editing
                ? '保存调整'
                : '创建并预览接入'
              : '查看接入说明'
            : '下一步 ' + i('ArrowRight', 15),
        ),
    )
    panel.classList.add('onboarding')
    const collect = () => {
      if (d.step === 0) d.name = q('#alias').value.trim()
      if (d.step === 1) d.preferences = q('#habits').value.trim()
      if (d.step === 2) {
        d.role = q('#role2').value
        d.future = q('#future').checked
        d.filenames = q('#filenames2')?.checked || false
      }
    }
    if (d.step === 0) {
      function selected() {
        d.selected = [...panel.querySelectorAll('.choose-agents input:checked')].map((x) => x.value)
        q('#alias-box').hidden = d.selected.length !== 1
        q('#forward').disabled = !d.selected.length
      }
      selected()
      panel.querySelectorAll('.choose-agents input').forEach((el) => (el.onchange = selected))
    }
    if (d.step === 1) {
      panel.querySelectorAll('[data-folder]').forEach(
        (el) =>
          (el.onclick = () =>
            run(async () => {
              collect()
              const k = el.dataset.folder
              if (!ui.bridge) d.paths[k] = { ref: 'sample', display: '演示 / ' + roots[k][0] }
              else {
                const r = await ask('chooseFolder')
                if (r.cancelled) return
                d.paths[k] = r
              }
              show()
            })),
      )
      panel.querySelectorAll('[data-reset]').forEach(
        (el) =>
          (el.onclick = () => {
            collect()
            delete d.paths[el.dataset.reset]
            show()
          }),
      )
    }
    if (d.step === 2) {
      q('#forward').disabled = true
      q('#approve').onchange = () => (q('#forward').disabled = !q('#approve').checked)
      for (const x of ['#future', '#role2', '#filenames2'])
        if (q(x))
          q(x).onchange = () => {
            q('#approve').checked = false
            q('#forward').disabled = true
          }
    }
    q('#before').onclick = () => {
      collect()
      if (d.step > 0) {
        --d.step
        show()
      } else panel.close()
    }
    q('#forward').onclick = () =>
      run(async () => {
        collect()
        if (d.step < 2) {
          d.step++
          show()
          return
        }
        if (!ui.bridge) {
          modal(
            '这是离线演示',
            '<p class="hint">正式使用时会列出本机即将写入的规则与配置，由本人决定是否写入。本预览没有读取目录，也没有创建连接。</p>',
            b('close', '完成', 'primary'),
          )
          return
        }
        const entries = d.selected.map((client) => {
          let name = d.selected.length === 1 && d.name ? d.name : clients[client]
          const prev = ui.agents.filter((x) => x.id !== d.editing)
          if (prev.some((x) => x.name === name) && !d.name) {
            let j = 2
            while (prev.some((x) => x.name === name + ' ' + j)) j++
            name += ' ' + j
          }
          const obj = {
            client,
            name,
            role: d.role,
            future: d.future,
            preferences: d.preferences,
            filenames: d.filenames,
          }
          for (const key of Object.keys(roots)) if (d.paths[key]) obj[key] = d.paths[key].ref
          return obj
        })
        const res = await ask(d.editing ? 'editAgent' : 'registerAgents', {
          confirm: true,
          entries,
          entry: d.editing || '',
        })
        draft = null
        ui.local()
        route('agents', '', 'files', false)
        if (d.editing) return flash('已更新权限和资料范围。')
        await previews(res.added)
      })
  }
  async function previews(ids) {
    const list = []
    for (let id of ids) {
      const a = ui.agents.find((x) => x.id === id)
      if (!a) continue
      const r = await ask('previewClient', { entry: id })
      list.push({ a, r })
    }
    if (!list.length) return
    const undo = list.length === 1 && list[0].r.undo
    const writable = list.filter(({ r }) => r.targets.length)
    const body = list
      .map(({ a, r }, j) => {
        const manual = a.client === 'mcp' || r.warning
        const core = r.targets.map((path) => '<li>' + e(path) + '</li>').join('')
        const path = JSON.stringify(r.command)
        const block = JSON.stringify(
          { mcpServers: { ['tracealong_' + a.id.slice(0, 8).toLowerCase()]: r.config } },
          null,
          2,
        )
        const codex = '[mcp_servers.tracealong]\ncommand = ' + path + '\nargs = ["--entry", "' + a.id + '"]'
        const config = a.client === 'codex' ? codex : block
        return (
          '<section class="preview-channel"><b>' +
          e(a.name) +
          '</b>　<small>' +
          kinds[a.client] +
          '</small>' +
          (r.warning ? '<p class="caution">' + e(r.warning) + '</p>' : '') +
          (core ? '<ul>' + core + '</ul>' : '') +
          (manual ? '<p>请把配置合并到客户端的本机 MCP 设置，保留原有项目。不要发送或公开配置。</p>' : '') +
          '<details ' +
          (manual ? 'open' : '') +
          '><summary>本机调用配置与规则</summary><textarea readonly class="codebox" id="cfg' +
          j +
          '">' +
          e(config) +
          '</textarea><button class="link" data-copy="' +
          j +
          '">复制配置</button><pre>' +
          e(r.rule) +
          '</pre></details></section>'
        )
      })
      .join('')
    modal(
      undo ? '解除客户端配置' : '核对客户端改动',
      '<p class="hint">' +
        (undo
          ? '仅还原由本应用添加且未被改动的内容。已运行的进程需要另行撤权。'
          : '仅写入下列本机文件。不会切换任何账号或安装模型。接入规则会提示 agent 在普通工作前查进展，完成后留记录。') +
        '</p>' +
        body +
        (writable.length
          ? '<p class="hint">确认后会' +
            (undo ? '撤下已登记的配置' : '添加专用规则或技能，客户端重启或开启新会话后生效') +
            '。已有同名配置、链接和手改内容会保留。</p>'
          : ''),
      b('close', writable.length ? '暂不改动' : '知道了') +
        (writable.length
          ? dialogButton('applyClient', undo ? '确认解除' : '确认写入 ' + writable.length + ' 个客户端')
          : ''),
    )
    panel.classList.add('onboarding')
    panel.querySelectorAll('[data-copy]').forEach(
      (btn) =>
        (btn.onclick = () =>
          run(async () => {
            await ask('copy', { text: q('#cfg' + btn.dataset.copy).value })
            btn.textContent = '已复制'
          })),
    )
    if (q('#applyClient'))
      q('#applyClient').onclick = () =>
        run(async () => {
          let failed = []
          for (const { a, r } of writable) {
            try {
              await ask(undo ? 'detachClient' : 'installClient', {
                entry: a.id,
                receipt: r.receipt,
                confirm: true,
              })
            } catch (ex) {
              failed.push(a.name + ' · ' + (ex.message || String(ex)))
            }
          }
          await ask('list')
          panel.close()
          ui.render()
          if (failed.length)
            return modal(
              '有入口需要手动检查',
              '<div class="hint">' + failed.map(e).join('<br>') + '</div>',
              b('close', '知道了'),
            )
          if (undo) return flash('已解除客户端配置。如需停用，请同时撤销入口。')
          verification(writable.map(({ a }) => a))
        })
  }
  function verification(entries) {
    const prompt =
      '请用 TraceAlong 调用 trace_status，只确认接入状态和读写范围。不要新建记录，不要查看私人文件。'
    const write = entries.some((a) => a.active && a.role !== 'read')
    const multi =
      entries.filter((a) => a.active && a.future).length > 1 &&
      entries.some((a) => a.active && a.future && a.role !== 'read')
    modal(
      '回到你的 agent',
      '<p class="hint">重新加载客户端或打开新会话，先用这句话验证接入。首次调用可能需要在客户端内允许本机工具。</p><blockquote>' +
        e(prompt) +
        '</blockquote>' +
        (write
          ? '<p>验证后，像往常一样说出要做的事。例如，在可写入口说「帮我做一份纸鸢春季巡展方案，记下依据和下一步」。</p>'
          : '<p>只读入口可以查阅已授权的工作，不会建立新记录。</p>') +
        (multi
          ? '<p>等第一条进展写入后，换到同样开启接续的另一个 agent，说「接着上次的纸鸢春季巡展做」。</p>'
          : '') +
        '<p class="hint">在「我的 agent」查看实际读取和写入时间。状态检查只产生读取回执。</p>',
      b('close', '知道了') + dialogButton('verifyCopy', '复制验证用语'),
    )
    q('#verifyCopy').onclick = () =>
      run(async () => {
        await ask('copy', { text: prompt })
        q('#verifyCopy').textContent = '已复制'
      })
  }
  function draw() {
    const list = ui.agents
    const receipt = (x) => (x ? when(x, true) : '暂无回执')
    view.innerHTML =
      '<section class="workspace connect"><div class="spaced w-title"><div><h1>我的 agent</h1><p>一个入口接续多件工作。配置好后，回到原来的客户端使用。</p></div>' +
      b('setup', i('Plus', 16) + '连接 agent', 'primary') +
      '</div>' +
      (list.length
        ? list
            .map((a) => {
              const status = !a.active
                ? '已暂停'
                : a.lastWrite
                  ? '已有写入'
                  : a.lastRead
                    ? '已有读取'
                    : a.installed.length
                      ? '已写入，等首次调用'
                      : '等待配置'
              const paths = Object.entries(roots)
                .filter(([k]) => a[k])
                .map(([k, [t]]) => t)
              return (
                '<article class="witem"><div class="spaced"><div><b>' +
                e(a.name) +
                '</b>　<span class="badge">' +
                status +
                '</span></div>' +
                '<div class="flex">' +
                (a.active ? b('testAgent:' + a.id, '验证接入', 'link') : '') +
                b('options:' + a.id, '调整范围', 'link') +
                b('client:' + a.id, a.installed.length ? '查看接入 / 解除' : '接入客户端', 'link red') +
                '</div></div>' +
                '<p>' +
                levels[a.role] +
                '　·　' +
                (a.future ? '自动接续普通新工作' : '仅明确关联的工作') +
                '　·　' +
                (paths.join('、') || '仅共享进展') +
                '</p>' +
                '<div class="receipts"><div><small>最近成功读取</small><p>' +
                receipt(a.lastRead) +
                '</p></div><div><small>最近成功写入</small><p>' +
                receipt(a.lastWrite) +
                '</p></div><div><small>最近一次调用</small><p>' +
                e(a.lastTool || '还没有') +
                '</p></div></div>' +
                '<div class="flex quick">' +
                b('scope:' + a.id, '查看可见事项', 'link') +
                b('pause:' + a.id, a.active ? '暂停' : '恢复', 'link') +
                b('forget:' + a.id, '撤销', 'link') +
                '</div></article>'
              )
            })
            .join('')
        : '<div class="setup-empty"><h2>先接入你已经在用的 agent</h2><p>它们能共享你允许的进展、查询知识与技能。新工作由 agent 建立，只有遇到不确定的匹配时才需要你选择。</p>' +
          b('setup', '开始配置 ' + i('ArrowRight', 16), 'primary') +
          '</div>') +
      '<div class="wgroup"><h3>怎么知道真的接上了？</h3><p>让 agent 执行 trace_status，再进行一次普通工作。若始终没有读写回执，请重启客户端，确认规则、技能和本机调用权限。已添加配置不等于已经调用。</p></div>' +
      '<div class="wgroup"><h3>必要时再单独设置</h3><p>新接入的 agent 不会继承旧事项或旧资料卡。可以为某一件事调整名单，也可保留完全独立的单事项入口。</p>' +
      b('access', '单项授权 ' + i('ChevronRight', 15), 'link') +
      '</div></section>'
  }
  function handle(action, key, p) {
    const a = ui.agents.find((x) => x.id === key)
    if (action === 'testAgent') {
      const a = ui.agents.find((x) => x.id === key)
      return a ? verification([a]) : flash('请刷新后重试。')
    }
    if (action === 'setup') {
      begin(ui.preset)
      return
    }
    if (!ui.bridge) return ui.about()
    if (action === 'members') {
      if (!ui.agents.length) return begin()
      modal(
        '谁可以接续这件事？',
        '<p class="hint">勾选后可读取标题、已共享的进展和获准的文件名等。私人备注不会自动共享。取消会移除对应的资料卡分配，并解除该入口的活动分工。</p>' +
          ui.agents
            .map(
              (x) =>
                '<label class="join"><input name="members" type="checkbox" value="' +
                e(x.id) +
                '" ' +
                (p.memberIDs.includes(x.id) ? 'checked' : '') +
                '>' +
                e(x.name) +
                '　·　' +
                levels[x.role] +
                (x.active ? '' : '（暂停中）') +
                '</label>',
            )
            .join(''),
        b('close', '取消') + dialogButton('saveMembers', '确认名单'),
      )
      q('#saveMembers').onclick = () =>
        run(async () => {
          await ask('members', {
            id: p.id,
            confirm: true,
            members: [...panel.querySelectorAll('input:checked')].map((x) => x.value),
          })
          panel.close()
          ui.render()
          flash('已调整此事项的范围。')
        })
      return
    }
    if (!a) return
    if (action === 'options') return begin('', a)
    if (action === 'client') return run(() => previews([key]))
    if (action === 'scope') {
      const visible = ui.mine.filter((p) => p.memberIDs.includes(key))
      return modal(
        a.name + ' · ' + (a.active ? '获准范围' : '已暂停'),
        '<p class="hint">以下事项已分配。包含共享摘要和已公开给参与方的记录，暂停期间禁止读取。</p>' +
          visible
            .map((p) => b('open:' + p.id, e(p.title) + (p.period ? '　' + e(p.period) : ''), 'shortcut'))
            .join('') +
          (visible.length ? '' : '<p>还没有获准的事项。</p>'),
        b('close', '返回'),
      )
    }
    if (action === 'pause')
      return run(async () => {
        await ask('toggleAgent', { entry: key })
        ui.render()
        flash(a.active ? '立即停止此入口的访问。' : '已重新启用此入口。')
      })
    if (action === 'forget') {
      modal(
        '撤销 ' + a.name + '？',
        '<p class="hint">立即停止访问，清除入口密钥，解除分工和资料卡分配。保留以前的进展与文件。' +
          (a.installed.length ? '客户端仍会保留失效的调用规则，建议先解除客户端配置。' : '') +
          '</p>',
        b('close', '取消') + dialogButton('forgetNow', '撤销本机入口'),
      )
      q('#forgetNow').onclick = () =>
        run(async () => {
          await ask('forgetAgent', { entry: key })
          panel.close()
          ui.render()
          flash('入口已撤销。')
        })
    }
  }
  return { draw, handle, begin }
}
