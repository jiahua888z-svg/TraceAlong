/* Additional project views. Data and actions stay in the parent view. */
;(() => {
  const fmt = (date) => {
    const d = new Date(date)
    return isNaN(d)
      ? ''
      : d.toLocaleDateString('zh-CN', { year: 'numeric', month: 'short', day: 'numeric' })
  }
  const fileIcon = (name) =>
    /\.(csv|xlsx?|numbers)$/i.test(name)
      ? 'Sheet'
      : /\.(key|pptx?)$/i.test(name)
        ? 'Presentation'
        : 'FileText'
  const tone = (f) =>
    f.status === '待核对' ? 'warn' : /已更新|本次提交/.test(f.status) ? 'green' : 'plain'
  const status = (f) => f.status || (f.carried ? '已沿用' : '本次提交')
  const latest = (p) => p.versions[p.versions.length - 1]
  const files = (p) => p.files || latest(p)?.files || []

  function sky(c) {
    let seed = 27
    const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647
    const g = c.getContext('2d')
    if (!g) return
    g.scale(2, 2)
    function point(x, y, r, color) {
      g.fillStyle = color
      g.beginPath()
      g.arc(x, y, r, 0, 2 * Math.PI)
      g.fill()
    }
    for (let n = 0; n < 940; n++) {
      point(
        rnd() * 1000,
        rnd() * 820,
        0.15 + rnd() ** 6 * 1.1,
        'rgba(246,230,196,' + (0.1 + rnd() * 0.6) + ')',
      )
    }
    g.translate(500, 410)
    g.rotate(-0.54)
    for (let n = 0; n < 13800; n++) {
      const a = rnd() * 6.28,
        q = rnd() + rnd() + rnd() - 1.5,
        v = Math.sin(a * 1.7 + 1)
      const r = 1 + q * (0.26 + 0.16 * v)
      point(
        453 * r * Math.cos(a),
        243 * r * Math.sin(a),
        0.12 + 0.85 * rnd() ** 3,
        'rgba(243,195,156,' + (0.03 + rnd() * 0.46 * (1 - Math.abs(q) * 0.7)) + ')',
      )
    }
    g.lineWidth = 0.7
    for (let n = 0; n < 38; n++) {
      g.strokeStyle = 'rgba(247,208,172,' + (0.014 + rnd() * 0.04) + ')'
      g.beginPath()
      g.ellipse(0, 0, 453 + (rnd() - 0.5) * 56, 243 + (rnd() - 0.5) * 52, 0.06 * (rnd() - 0.5), 0, 6.29)
      g.stroke()
    }
    for (let n = 0; n < 960; n++) {
      const r = 57 + Math.pow(rnd(), 2) * 101,
        a = rnd() * 6.28
      point(r * Math.cos(a), r * Math.sin(a), rnd() * 0.95, 'rgba(253,127,79,' + (0.05 + rnd() * 0.7) + ')')
    }
  }

  function gallery(root, projects, p, api) {
    const { icon: i, esc: e } = api
    const cards = projects.map((item, j) => {
      const pending = files(item).filter((f) => tone(f) === 'warn').length
      const count = files(item).length
      return (
        '<button class="ta-book" type="button" data-idx="' +
        j +
        '" aria-pressed="' +
        (p === item) +
        '">' +
        '<span class="ta-cover ta-p' +
        ([1, 2, 3, 4].includes(item.cover) ? item.cover : 1) +
        '">' +
        '<span>Nº ' +
        String(j + 1).padStart(2, '0') +
        '</span></span>' +
        '<span class="ta-hline"><b class="ta-cut">' +
        e(item.title) +
        '</b>' +
        i('ChevronRight', 16) +
        '</span>' +
        '<span class="ta-hline ta-info"><span>' +
        (item.done
          ? '已完成'
          : pending
            ? '待核对 ' + pending + ' 份'
            : count
              ? count + ' 份文件'
              : '尚未留版') +
        '</span>' +
        '<time>' +
        fmt(item.updated) +
        '</time></span></button>'
      )
    })
    root.innerHTML =
      '<div class="ta-gallery"><div class="ta-hline ta-head"><h2>事项簿</h2>' +
      '<button class="ta-primary" data-act="new">' +
      i('Plus', 17) +
      '新建事项</button></div>' +
      '<div class="ta-books">' +
      cards.join('') +
      '</div>' +
      '<div class="ta-inspect"></div></div>'
    const inspect = root.querySelector('.ta-inspect')
    const buttons = [...root.querySelectorAll('.ta-book')]
    function show(current) {
      const docs = files(current),
        v = latest(current)
      buttons.forEach((b, j) => b.setAttribute('aria-pressed', projects[j] === current))
      inspect.innerHTML =
        '<div class="ta-brief"><div class="ta-info">' +
        (current.done ? '已完成' : '进行中') +
        '　/　' +
        fmt(current.updated) +
        '</div><h3>' +
        e(current.title) +
        '</h3>' +
        '<p>' +
        e(current.note || v?.note || '打开事项，记录下一步。') +
        '</p>' +
        '<div class="ta-buttons"><button class="ta-primary" data-act="read">打开事项 ' +
        i('ArrowRight', 17) +
        '</button>' +
        '<button class="ta-link" data-act="map">' +
        i('Orbit', 18) +
        '查看星图</button></div></div>' +
        '<div class="ta-gallery-files"><div class="ta-hline"><strong>关联文件 · ' +
        docs.length +
        ' 份</strong>' +
        '<span class="ta-info">' +
        (v ? '最近留存 第 ' + Number(v.number) + ' 版' : '无历史留存') +
        '</span></div>' +
        (docs
          .map(
            (f) =>
              '<div class="ta-doc">' +
              i(fileIcon(f.name), 17) +
              '<span class="ta-cut">' +
              e(f.name) +
              '</span><small class="ta-' +
              tone(f) +
              '">' +
              e(status(f)) +
              '</small></div>',
          )
          .join('') || '<p class="ta-info">留存第一版后，文件会出现在这里。</p>') +
        '</div>'
      inspect.querySelector('[data-act="read"]').onclick = () => api.open(current.id)
      inspect.querySelector('[data-act="map"]').onclick = () => {
        api.select(current.id)
        api.go('map')
      }
    }
    buttons.forEach(
      (b, j) =>
        (b.onclick = () => {
          api.select(projects[j].id)
          show(projects[j])
          inspect.scrollIntoView({ block: 'nearest' })
        }),
    )
    root.querySelector('[data-act="new"]').onclick = () => api.create()
    show(p)
  }

  function map(root, projects, p, api) {
    const { icon: i, esc: e } = api
    const docs = files(p)
    const demo = api.demo && p.title === '春季巡展提案'
    const nodes = docs.map((f) => ({
      title: f.name,
      icon: fileIcon(f.name),
      tone: tone(f),
      file: f,
      hint: status(f),
      text:
        demo && tone(f) === 'warn'
          ? '运输预算已调整。核对演示稿中的金额，并复查由它导出的 PDF。'
          : f.carried
            ? '沿用上一批已留存的文件。'
            : '这份文件与当前事项关联。',
    }))
    for (const v of [...p.versions].reverse())
      nodes.push({
        title: '第 ' + Number(v.number) + ' 版留存',
        icon: 'History',
        tone: 'gold',
        version: v,
        hint: fmt(v.date),
        text: v.note || '已留存 ' + v.files.length + ' 份文件。',
      })
    if (p.note)
      nodes.push({
        title: '事项记录',
        icon: 'NotebookText',
        tone: 'gold',
        hint: fmt(p.updated),
        text: p.note,
      })
    root.innerHTML =
      '<div class="ta-sky"><div class="ta-field"><canvas width="2000" height="1640" aria-hidden="true"></canvas>' +
      '<div class="ta-hline ta-toolbar"><b>事项星图</b><label><select aria-label="选择事项">' +
      projects
        .map(
          (item, j) =>
            '<option value="' +
            j +
            '" ' +
            (p === item ? 'selected' : '') +
            '>' +
            e(item.title) +
            '</option>',
        )
        .join('') +
      '</select>' +
      i('ChevronDown', 14) +
      '</label></div><div class="ta-graph"></div>' +
      '<div class="ta-hline ta-legend"><span>实线 · 所属事项</span>' +
      (demo ? '<span class="ta-warn">虚线 · 关联核对</span>' : '') +
      '</div></div>' +
      '<div class="ta-side"></div></div>'
    sky(root.querySelector('canvas'))
    root.querySelector('select').onchange = (ev) => {
      const next = projects[Number(ev.target.value)]
      if (!next) return
      api.select(next.id)
      map(root, projects, next, api)
    }
    const side = root.querySelector('.ta-side'),
      graph = root.querySelector('.ta-graph')
    const slots = [
      [18, 43],
      [58, 21],
      [83, 42],
      [75, 69],
      [27, 71],
      [33, 21],
      [51, 80],
    ]
    const pages = Math.max(1, Math.ceil(nodes.length / slots.length))
    function display(active = -1) {
      const base = active < 0 ? 0 : Math.floor(active / slots.length) * slots.length
      const local = nodes.slice(base, base + slots.length)
      const at = (j) => {
        if (local.length >= 5) return slots[j]
        return [
          [20, 40],
          [75, 26],
          [77, 65],
          [23, 69],
        ][j]
      }
      const rays = local
        .map((node, j) => {
          const [x, y] = at(j)
          return (
            '<path d="M50 50 Q ' +
            ((x + 50) / 2 + (y - 50) * 0.19) +
            ' ' +
            ((y + 50) / 2 - (x - 50) * 0.19) +
            ' ' +
            x +
            ' ' +
            y +
            '" />'
          )
        })
        .join('')
      const chains =
        demo && base === 0
          ? ['xlsx', 'pptx', 'pdf'].map((ext) =>
              local.findIndex((n) => n.file?.name.toLowerCase().endsWith('.' + ext)),
            )
          : []
      const trace =
        chains.length && !chains.includes(-1) && local.some((n) => n.tone === 'warn')
          ? '<polyline points="' + chains.map((j) => at(j).join(',')).join(' ') + '" />'
          : ''
      graph.innerHTML =
        '<svg viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true">' +
        rays +
        trace +
        '</svg>' +
        local
          .map(
            (n, j) =>
              '<button class="ta-node ta-' +
              n.tone +
              '" data-node="' +
              (base + j) +
              '" aria-pressed="' +
              (active === base + j) +
              '" style="left:' +
              at(j)[0] +
              '%;top:' +
              at(j)[1] +
              '%">' +
              i(n.icon, 21) +
              '<span>' +
              e(n.title) +
              '</span></button>',
          )
          .join('') +
        '<button class="ta-node ta-core" data-node="-1">' +
        i('FolderOpen', 38) +
        '<span>' +
        e(p.title) +
        '</span></button>' +
        (pages > 1
          ? '<button class="ta-next" data-node="' +
            ((base + slots.length) % (pages * slots.length)) +
            '">' +
            (base / slots.length + 1) +
            ' / ' +
            pages +
            '　下一组 ' +
            i('ChevronRight', 14) +
            '</button>'
          : '')
      const node = nodes[active]
      const detail = node
        ? '<div class="ta-kicker">' +
          e(node.hint) +
          '</div><h3>' +
          e(node.title) +
          '</h3><p>' +
          e(node.text) +
          '</p>' +
          (node.version
            ? node.version.files
                .map(
                  (f) =>
                    '<div class="ta-doc">' +
                    i(fileIcon(f.name), 16) +
                    '<span class="ta-cut">' +
                    e(f.name) +
                    '</span></div>',
                )
                .join('')
            : '')
        : '<div class="ta-kicker">' +
          (p.done ? '已完成' : '进行中') +
          ' · ' +
          fmt(p.updated) +
          '</div><h3>' +
          e(p.title) +
          '</h3>' +
          (demo && nodes.some((n) => n.tone === 'warn')
            ? '<div class="ta-delta"><del>¥9,600</del>' + i('ArrowRight', 17) + ' ¥12,800</div>'
            : '') +
          '<p>' +
          e(p.note || latest(p)?.note || '尚无工作记录。') +
          '</p>'
      side.innerHTML =
        '<div class="ta-article">' +
        detail +
        '</div>' +
        (nodes.length
          ? '<h4>关联 · ' +
            nodes.length +
            '</h4><div class="ta-scroll">' +
            nodes
              .map(
                (n, j) =>
                  '<button data-node="' +
                  j +
                  '" class="ta-doc" aria-pressed="' +
                  (active === j) +
                  '">' +
                  i(n.icon, 17) +
                  '<span class="ta-cut">' +
                  e(n.title) +
                  '</span>' +
                  (n.file ? '<small class="ta-' + n.tone + '">' + e(n.hint) + '</small>' : '') +
                  '</button>',
              )
              .join('') +
            '</div>'
          : '<p>保存成果后，星图将显示关联文件与版本。</p>') +
        '<button class="ta-primary" data-act="read">打开事项 ' +
        i('ArrowRight', 17) +
        '</button>'
      side.querySelector('[data-act="read"]').onclick = () => api.open(p.id)
      root.querySelectorAll('[data-node]').forEach(
        (btn) =>
          (btn.onclick = () => {
            const idx = Number(btn.dataset.node)
            const fromList = side.contains(btn)
            display(idx)
            const next = (fromList ? side : graph).querySelector('[data-node="' + idx + '"]')
            next?.focus({ preventScroll: true })
            if (fromList) next?.scrollIntoView({ block: 'nearest' })
          }),
      )
    }
    display()
  }

  window.drawExtra = (el, mode, projects, selectedId, api) => {
    if (!projects.length) {
      el.innerHTML =
        '<div class="ta-empty">' +
        api.icon(mode === 'map' ? 'Orbit' : 'FolderOpen', 44) +
        '<h2>还没有事项</h2><button class="ta-primary">' +
        api.icon('Plus', 16) +
        '新建事项</button></div>'
      el.querySelector('button').onclick = () => api.create()
      return
    }
    const p = projects.find((p) => p.id === selectedId) || projects[0]
    ;(mode === 'map' ? map : gallery)(el, projects, p, api)
  }
})()
