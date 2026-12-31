'use strict'
;(() => {
  // All four waypoints are attached to the same centreline as the brush.
  // No hero image or vendor branding. The grain is deterministic on redraw.
  const points = [
    [0.121, 0.44],
    [0.366, 0.56],
    [0.63, 0.44],
    [0.87, 0.56],
  ]
  function ink(canvas) {
    const w = 1440,
      h = 320
    const g = canvas.getContext('2d')
    if (!g) return
    let seed = 361
    function r() {
      seed = (seed * 16807) % 2147483647
      return seed / 2147483647
    }
    const p = points.map(([x, y]) => [w * x, h * y])
    const segments = [
      [[-24, 220], [44, 211], [94, 147], p[0]],
      [p[0], [320, 113], [368, 250], p[1]],
      [p[1], [658, 116], [757, 112], p[2]],
      [p[2], [1045, 165], [1101, 248], p[3]],
      [p[3], [1345, 142], [1403, 76], [1474, 78]],
    ]
    const bez = (j, t, k) => {
      const s = 1 - t,
        a = segments[j]
      return a[0][k] * s ** 3 + 3 * a[1][k] * s * s * t + 3 * a[2][k] * s * t * t + a[3][k] * t ** 3
    }
    function path(j, t) {
      const center = bez(j, t, 1),
        taper = (j + t) / segments.length
      return [
        bez(j, t, 0),
        center,
        (0.8 + Math.sin(Math.PI * taper) * 0.6) *
          (0.75 + 0.24 * Math.sin(14 * taper - 0.5) + 0.38 * Math.cos(24 * taper + 2)) *
          Math.min(1, 6 * taper, 4.8 * (1 - taper)),
      ]
    }
    g.scale(2, 2)
    // Dry and wet bundles of bristles, one bold edge and one feathery edge.
    for (let n = 0; n < 175; n++) {
      const u = r() * 2 - 1,
        edge = Math.abs(u),
        tilt = r() - 0.5,
        width = 0.26 + 1.1 * r(),
        wave = r() * 6
      const layer = n < 20
      g.beginPath()
      for (let j = 0; j < 5; j++) {
        for (let k = 0; k <= 115; k++) {
          const t = k / 115,
            [x, y, weight] = path(j, t)
          const dy =
            weight * (u * (layer ? 17 : 10) + tilt * 3) +
            Math.sin(x / 38 + wave) * edge * 0.95 +
            (r() - 0.5) * edge * 0.8
          if (j === 0 && k === 0) g.moveTo(x, y + dy)
          else if (edge > 0.88 && r() < 0.075) g.moveTo(x, y + dy)
          else g.lineTo(x, y + dy)
        }
      }
      g.strokeStyle = 'rgba(33,30,25,' + (layer ? 0.06 : 0.4 * (1 - 0.52 * edge)) + ')'
      g.lineWidth = width
      g.stroke()
    }
    for (let n = 0; n < 38; n++) {
      let [a, b] = p[1],
        [x, y] = p[2]
      g.beginPath()
      g.moveTo(a, b)
      g.bezierCurveTo(614, 221 + r() * 18, 800, 245 + r() * 25, x, y)
      g.lineWidth = 0.4 + r() * 0.75
      g.strokeStyle = 'rgba(174,61,36,' + (0.05 + r() * 0.14) + ')'
      g.stroke()
    }
    for (let n = 0; n < 440; n++) {
      const j = Math.floor(r() * 5),
        t = r(),
        [x, y, weight] = path(j, t)
      g.fillStyle = 'rgba(42,34,22,' + (0.08 + 0.33 * r()) + ')'
      g.beginPath()
      g.arc(x, y + (r() - 0.5) * weight * 47, 0.17 + Math.pow(r(), 5) * 1.3, 0, 6.29)
      g.fill()
    }
  }
  window.drawJourney = function (ui, state) {
    const { i, esc: e, view, btn: b, q, items, last, when } = ui
    const demo = ui.demo,
      empty = !items().length
    const p = demo ? items()[0] : ui.current()
    if (demo) ui.select(items()[0].id)
    const latest = p && last(p)
    const actual = !demo && !empty
    const agents = p?.grants || []
    const shared = (p?.log || []).filter((ev) => ev.shared)
    const recent = shared.at(-1)
    const progress = recent?.result || p?.summary || ''
    const changed = p?.review || []
    const ready = ui.agents.filter((a) => a.active)
    const usable = ready.some((a) => a.role !== 'read')
    const called = ready.filter((a) => a.lastRead || a.lastWrite)
    const short = (s, count) => {
      const letters = Array.from((s || '').replace(/\s+/g, ' ').trim())
      return letters.length <= count ? letters.join('') : letters.slice(0, count).join('') + '…'
    }
    const now = state.exampleFinished
    const projectID = (demo ? 'example' : 'own') + (p?.id || '')
    if (state.lastID !== projectID) {
      state.step = demo ? (now ? 3 : 2) : 0
      state.lastID = projectID
    }
    const steps = empty
      ? [
          ['agent', '开始对话', '在常用客户端里提出需求'],
          ['资料', '查找依据', '按需查知识和技能'],
          ['agent', '接着做', '只带入获准的进展'],
          ['你', '回看结果', '随时确认或调整范围'],
        ]
      : actual
        ? [
            [
              recent ? short(recent.author, 13) : 'agent',
              '上次进展',
              recent ? when(recent.date) + ' · 记下进展' : progress ? '已填写共享摘要' : '暂无共享进展',
            ],
            ['依据', '为什么这样做', recent?.proof ? '当时的依据已记录' : '等待补充依据'],
            ['agent', '谁能接手', agents.length ? agents.length + ' 个已授权入口' : '仅自己可见'],
            [
              '你',
              p.done ? '本轮已完成' : '下一步',
              changed.length
                ? changed.length + ' 份文件待核对'
                : p.done
                  ? '可以回看当时的记录'
                  : recent?.next
                    ? '已记下后续安排'
                    : '回到 agent 继续对话',
            ],
          ]
        : [
            ['agent A', '写下进展', '第 2 版 · 已留存 4 份'],
            ['你', '调整预算', '运输费 9,600 → 12,800 元'],
            ['agent B', '接手提案', '读取进展，找出两份待改稿'],
            ['你', now ? '已留第 3 版' : '核对并留版', '更新 3 份 · 沿用 1 份'],
          ]
    // One path and one selected stop replace the dashboard on first launch.
    q('#bar').innerHTML =
      '<div class="brand"><img alt="" src="assets/logo.png"><strong>TraceAlong</strong><span>轨迹</span></div>' +
      '<nav class="trailNav">' +
      [
        ['agents', 'agent'],
        ['home', '轨迹'],
        ['detail', '记录'],
        ['gallery', '事项簿'],
        ['map', '星图'],
      ]
        .map(([a, s]) => b(a, s, 'navlink'))
        .join('') +
      '</nav>' +
      '<div class="tools">' +
      b('search', i('Search', 19), 'iconbtn', '搜索 · ⌘ K') +
      b('storage', i('Database', 18), 'iconbtn', '数据管理') +
      b('help', i('CircleHelp', 18), 'iconbtn', '使用说明') +
      (ui.bridge && ui.agents.length
        ? b('agents', '我的 agent ' + i('ArrowRight', 16), 'primary')
        : b('setup', i('Plus', 16) + (ui.bridge ? '连接 agent' : '体验配置'), 'primary')) +
      '</div>'
    let chooser = ''
    if (actual) {
      chooser =
        '<select id="journeyChoice" aria-label="选择一件事">' +
        items()
          .map(
            (x, j) =>
              '<option value="' +
              j +
              '" ' +
              (x.id === p.id ? 'selected' : '') +
              '>' +
              e(x.title + (x.period ? ' · ' + x.period : '')) +
              '</option>',
          )
          .join('') +
        '</select>'
    }
    const scene = demo ? '春季巡展提案　/　交接演练' : actual ? '我的轨迹' : '从第一件事开始'
    view.innerHTML =
      '<section class="journey-page">' +
      '<div class="manifest"><div class="lead-in"><em></em>' +
      scene +
      '</div>' +
      (actual
        ? '<div class="headline">' + chooser + '</div>'
        : '<h1>换个 <em>agent</em>，接着上次做<span>。</span></h1>') +
      '<p>' +
      (actual
        ? '上次做了什么，为什么这样做，接下来交给谁。'
        : '接入一次，照常对话。让不同的 agent 记得上次做到哪，以及接下来该做什么。') +
      '</p>' +
      '<div class="space-switch">' +
      (ui.bridge
        ? b(
            'switch',
            i(demo ? 'FolderOpen' : 'PlayCircle', 16) + (demo ? '我的事项' : '查看交接演练'),
            'link',
          )
        : '<span>虚构示例 · 离线体验</span>') +
      '</div></div>' +
      '<div class="ink-route" aria-label="工作接力步骤"><canvas width="2880" height="640" aria-hidden="true"></canvas>' +
      steps
        .map(
          ([who, title, note], j) =>
            '<button data-step="' +
            j +
            '" style="left:' +
            points[j][0] * 100 +
            '%;top:' +
            points[j][1] * 100 +
            '%" class="stop s' +
            j +
            '" aria-label="' +
            e(who + ' ' + title) +
            '"><span class="brushdot"></span><span class="station"><span class="actor"><span class="num">0' +
            (j + 1) +
            '</span>　' +
            e(who) +
            '</span><b>' +
            e(title) +
            '</b><span class="explain">' +
            e(note) +
            '</span></span></button>',
        )
        .join('') +
      '</div>' +
      '<div class="fold" aria-live="polite"></div>' +
      '<div class="journeyEnd"><span>' +
      (actual
        ? '这件事只分享你授权的内容。'
        : demo
          ? '沿线点击查看每一步。演练未连接真实 agent。'
          : '我的事项只保存在本机，首次使用可以先查看演练。') +
      '</span><div class="flex">' +
      (demo && ui.bridge ? b('practice', i('FolderOutput', 15) + '取出演练文件', 'link') : '') +
      (actual
        ? latest
          ? b('history', '交付历史 ' + i('ArrowUpRight', 15), 'link')
          : b('section:trail', '全部记录 ' + i('ArrowUpRight', 15), 'link')
        : b('gallery', '浏览事项簿 ' + i('ArrowUpRight', 15), 'link')) +
      '<button id="earlier" aria-label="上一步">' +
      i('ArrowLeft') +
      '</button><span id="counter"></span><button id="later" aria-label="下一步">' +
      i('ArrowRight') +
      '</button></div></div></section>'
    ink(q('.ink-route canvas'))
    function excerpt(a, s) {
      return '<div class="pair"><span>' + e(a) + '</span><b>' + e(s) + '</b></div>'
    }
    function draw(step) {
      state.step = step
      view
        .querySelectorAll('[data-step]')
        .forEach((el) => el.setAttribute('aria-pressed', +el.dataset.step === step))
      q('#counter').textContent = step + 1 + ' / 4'
      q('#earlier').disabled = step === 0
      q('#later').disabled = step === 3
      const sample = [
        [
          '记住第一稿做到哪了',
          'agent A 记下采用的报价和待确认的运费，连同你指定的四份文件一起留存。',
          '3 月 15 日　·　16:35',
          excerpt('交接进展', '初稿完成，运费待确认') + excerpt('本机留存', '第 2 版 · 4 份'),
          '看看哪里变了',
        ],
        [
          '你说，按新报价走',
          '你告诉 agent A，承运方换了报价。它记下改动依据，更新预算，并标出受影响的提案和 PDF。',
          '3 月 18 日　·　09:42',
          excerpt('上次留存', '9,600 元') + excerpt('本次预算', '12,800 元　＋3,200'),
          '交给 agent B',
        ],
        [
          '接手时，不用重讲一遍',
          '换到 agent B，只说「接着做巡展提案」。它读到上次的进展和新报价，知道要改哪两份。',
          '3 月 18 日　·　10:05',
          excerpt('agent A 留下', '新报价已确认，待改提案') + excerpt('agent B 接手', '复核提案，再导出 PDF'),
          '核对这一次交付',
        ],
        [
          now ? '新旧两套都能找回' : '最后由你决定留哪几份',
          now
            ? '第 3 版已在演练中留存。第 2 版的文件仍是当时的内容。重播不会影响你的真实事项。'
            : '预算、提案和 PDF 已对应新金额。出行说明没有引用运输费，可以从第 2 版沿用。',
          '3 月 18 日　·　10:26',
          excerpt('更新 3 份', '预算表、提案、PDF') + excerpt('沿用 1 份', '出行说明.docx'),
          now ? '重新演练' : '模拟留存第 3 版',
        ],
      ]
      let values = sample[step],
        main = '',
        other = ''
      if (empty)
        values = [
          [
            usable ? '回到你的 agent，直接说需求' : '在熟悉的 agent 里开始',
            usable
              ? '试着说「帮我做一份春季巡展方案，记下依据和下一步」。收到进展后，这里会显示真实记录。'
              : ready.length
                ? '当前入口只读。要让 agent 自动记下进展，请在「我的 agent」调整读写范围。'
                : '选择一个常用的 agent。让它在有实际进展时建立记录，无需先在这里新建事项。',
            '第一次对话',
            excerpt('可用入口', ready.length + ' 个') + excerpt('有调用记录', called.length + ' 个'),
          ],
          [
            '只查需要的资料',
            '从已选的知识库或技能目录查找相关说明。没有配置目录时，也可以接续文字进展。',
            '资料范围',
            excerpt('可查知识', ready.filter((a) => a.knowledge).length + ' 个入口') +
              excerpt('可查技能', ready.filter((a) => a.skills).length + ' 个入口'),
          ],
          [
            '换个 agent 也能接着做',
            '两个入口都开启新工作接续后，在第二个客户端说「接着上次的巡展方案做」。已存在的工作需要单独授权。',
            '未来的普通工作',
            excerpt('自动接续', ready.filter((a) => a.future).length + ' 个入口') +
              excerpt('私人备注', '不共享'),
          ],
          [
            '需要时回来看看',
            '在「我的 agent」核对实际读取和写入记录。可以随时暂停接入，或调整可见范围。',
            '接入状态',
            excerpt('最近有读取', ready.filter((a) => a.lastRead).length + ' 个入口') +
              excerpt('最近有写入', ready.filter((a) => a.lastWrite).length + ' 个入口'),
          ],
        ][step]
      if (actual) {
        const named = agents.map((a) => a.name).join('、')
        const real = [
          [
            recent
              ? short(recent.author, 16) + ' 留下的进展'
              : progress
                ? '这件事的共享摘要'
                : '还没有共享进展',
            short(progress, 112) ||
              (agents.length
                ? '回到已授权的 agent，直接说要做的事。它写入进展后，这里会显示结果。'
                : '这件事目前只有你可见。需要接续时，选择可以参与的 agent。'),
            recent ? when(recent.date, true) : '接续记录',
            excerpt('当时依据', short(recent?.proof, 34) || '暂无记录') +
              excerpt('下一步', p.done ? '本轮已完成' : short(recent?.next, 34) || '尚未填写'),
            '查看工作记录',
          ],
          [
            '当时为什么这样做',
            short(recent?.proof, 146) ||
              '这条进展还没有记录依据。请查看工作记录中的原始说明，或向参与的 agent 核实。',
            '修改依据',
            excerpt('对应进展', short(progress, 45) || '暂无记录') +
              excerpt('记录人', short(recent?.author, 22) || '未记录'),
            '查看完整记录',
          ],
          [
            agents.length ? '可以接手这件事的 agent' : '这件事只有你可见',
            agents.length
              ? short(named, 104) + '。仅列出当前授权范围，实际调用以接入记录为准。'
              : '新增入口不会自动看到这件事。你可以单独选择允许接续的 agent。',
            '接续范围',
            excerpt('共享进展', shared.length + ' 条') + excerpt('私人备注', '不共享'),
            '调整接续范围',
          ],
          [
            p.done ? '这轮工作已完成' : changed.length ? '先核对配套文件' : '接下来做什么',
            p.done
              ? '仍可回看当时的依据和结果。'
              : short(recent?.next, 110) ||
                (changed.length
                  ? '待核对的文件包括 ' + short(changed.join('、'), 90)
                  : '还没有写下下一步。继续在常用的 agent 里对话就好。'),
            '接续提示',
            excerpt('进展状态', p.done ? '本轮已完成' : recent ? '已记录' : '等待记录') +
              excerpt(
                changed.length ? '待核对' : '最近留存',
                changed.length
                  ? changed.length + ' 份文件'
                  : latest
                    ? '第 ' + latest.number + ' 版'
                    : '仅文字接续',
              ),
            changed.length ? '核对相关文件' : '查看交接摘要',
          ],
        ]
        values = real[step]
        main = b(
          ['section:trail', 'section:trail', 'access', changed.length ? 'section:files' : 'handoff'][step],
          e(values[4]) + i('ArrowRight', 16),
          'primary',
        )
        other = b(
          ['access', 'context', 'agents', latest ? 'history' : 'section:trail'][step],
          ['核对接续范围', '查看资料卡', '我的 agent', latest ? '交付历史' : '工作记录'][step],
          'link',
        )
      } else {
        main =
          '<button id="advance" class="primary">' +
          (empty ? (ui.agents.length ? '我的 agent' : '连接 agent') : values[4]) +
          i('ArrowRight', 16) +
          '</button>'
        other = empty
          ? b('switch', '查看演练', 'link')
          : b(
              ['history', 'map', 'handoff', now ? 'history' : 'detail'][step],
              ['查看交付历史', '查看关联星图', '查看交接摘要', now ? '查看第 3 版' : '查看文件清单'][step],
              'link',
            )
      }
      q('.fold').innerHTML =
        '<div class="fold-first"><div class="trail-date">' +
        e(values[2]) +
        '</div><h2>' +
        e(values[0]) +
        '</h2><p>' +
        e(values[1]) +
        '</p></div><div class="fold-middle">' +
        values[3] +
        '</div><div class="fold-last">' +
        main +
        other +
        '</div>'
      if (q('#advance'))
        q('#advance').onclick = () => {
          if (empty) return ui.agents.length ? ui.route('agents') : ui.setup()
          if (step < 3) return draw(step + 1)
          state.exampleFinished = !state.exampleFinished
          ui.demoFinish(state.exampleFinished)
          state.step = state.exampleFinished ? 3 : 0
          window.drawJourney(ui, state)
        }
    }
    view.querySelectorAll('[data-step]').forEach((el) => (el.onclick = () => draw(+el.dataset.step)))
    q('#earlier').onclick = () => draw(Math.max(0, state.step - 1))
    q('#later').onclick = () => draw(Math.min(3, state.step + 1))
    if (q('#journeyChoice'))
      q('#journeyChoice').onchange = (ev) => ui.route('home', items()[+ev.target.value].id)
    draw(state.step)
  }
})()
