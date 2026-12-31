'use strict'
window.traceFiles = function (ui) {
  const { q, i, esc, btn, modal, ask, flash, last, rows, sz, run, route } = ui
  const key = (f) => f.name.normalize('NFC').toLowerCase()
  const txt = (s) => esc(s)
  function links(p) {
    const v = last(p)
    if (!v) return '<p class="empty">保存第一批成果后，可登记文件之间的引用。</p>'
    const files = v.files.map((f) => f.name)
    const opts = files.map((name, j) => '<option value="' + j + '">' + txt(name) + '</option>').join('')
    let existing = p.links.slice()
    const auto = files
      .filter((n) => /\.(xlsx?|docx?|pptx?|numbers|key|pages|md|ods|odt|odp)$/i.test(n))
      .map((n) => ({
        source: n,
        target: files.find((t) => t.toLowerCase() === n.replace(/\.[^.]+$/, '.pdf').toLowerCase()),
      }))
      .filter((x) => x.target)
    function line(l, n) {
      return (
        '<div class="relrow"><span>' +
        txt(l.source) +
        '</span>' +
        i('ArrowRight') +
        '<span>' +
        txt(l.target) +
        '</span>' +
        (n < 0
          ? '<small>同名导出</small>'
          : ui.demo
            ? ''
            : '<button type="button" class="iconbtn" title="移除此关系" aria-label="移除此关系" data-del-link="' +
              n +
              '">' +
              i('X', 17) +
              '</button>') +
        '</div>'
      )
    }
    function fill() {
      const extra = auto.filter(
        (x) => !existing.some((y) => y.source === x.source && y.target === x.target),
      )
      return (
        existing.map(line).join('') + extra.map((l) => line(l, -1)).join('') ||
        '<p class="hint">暂未登记引用。选择来源和受影响的成果即可添加。</p>'
      )
    }
    if (!ui.demo)
      queueMicrotask(() => {
        if (!q('#relations')) return
        const draw = () => {
          q('#relations').innerHTML = fill()
          q('#relations')
            .querySelectorAll('[data-del-link]')
            .forEach(
              (b) =>
                (b.onclick = () => {
                  existing.splice(+b.dataset.delLink, 1)
                  draw()
                  q('#commitLinks').disabled = false
                }),
            )
        }
        draw()
        if (q('#addLink')) {
          q('#dst').selectedIndex = 1
          q('#addLink').onclick = () => {
            const source = files[+q('#src').value],
              target = files[+q('#dst').value]
            if (source === target) return flash('请选两份不同的文件。')
            if (existing.concat(auto).some((x) => x.source === source && x.target === target))
              return flash('这条关系已存在。')
            existing.push({ source, target })
            draw()
            q('#commitLinks').disabled = false
          }
        }
        q('#commitLinks').onclick = () =>
          run(async () => {
            await ask('links', { id: p.id, revision: p.revision, links: existing })
            ui.render()
            flash('引用关系已保存。')
          })
      })
    return (
      '<p class="hint">左侧是数据来源，右侧是引用它的文件。留新版本时，来源变化会沿箭头提示复核。Office 文稿与同名 PDF 会自动配对，内容仍需本人判断。</p>' +
      '<div id="relations">' +
      fill() +
      '</div>' +
      (ui.demo
        ? ''
        : (files.length < 2
            ? '<p class="hint">至少需要两份成果。</p>'
            : '<div class="relrow addrow"><select aria-label="来源" id="src">' +
              opts +
              '</select>' +
              i('ArrowRight') +
              '<select aria-label="受影响文件" id="dst">' +
              opts +
              '</select><button id="addLink" type="button" class="minor">添加</button></div>') +
          '<div class="end"><button type="button" id="commitLinks" class="minor" disabled>保存关系</button></div>')
    )
  }
  function save(p) {
    if (!p) return
    if (ui.demo)
      return modal(
        '留存一版 · 演示',
        '<p class="hint">这里只演示核对方式，不读写任何文件。</p>' +
          rows(p.files) +
          '<p class="progress">' +
          (p.review.length
            ? '运输预算变动后，提案和 PDF 都要复核；与金额无关的出行说明可以沿用。'
            : '使用本机资料时可以选新文件，也可以逐份勾选沿用件。') +
          '</p>',
        btn('close', '知道了', 'primary'),
      )
    if (p.done) return flash('已完成事项需先重新打开。')
    const v = last(p),
      old = v?.files || []
    let added = [],
      carry = new Set(),
      note = '',
      title = '留存第 ' + ((v?.number || 0) + 1) + ' 版'
    function args() {
      return {
        id: p.id,
        revision: p.revision,
        base: v?.number || 0,
        tokens: added.map((f) => f.token),
        carry: [...carry],
        note,
      }
    }
    function edit() {
      modal(
        title,
        '<p class="hint">原件保持原位。请选已保存的普通文件，核对后整批复制到本机。</p>' +
          '<div class="spaced"><b>本次提交</b><button type="button" class="minor" id="pick">' +
          i('Plus', 16) +
          '选择文件</button></div><div id="picked"></div><div id="prev"></div>' +
          '<label class="field">本版说明<textarea id="verNote" maxlength="5000" placeholder="这次改了什么？">' +
          txt(note) +
          '</textarea></label><div id="counts"></div>',
        btn('close', '取消') + '<button id="reviewBatch" class="primary">预览并核对</button>',
      )
      function redraw() {
        q('#picked').innerHTML =
          added
            .map(
              (f, n) =>
                '<div class="fileline">' +
                i('FileText') +
                '<span class="cut" title="' +
                txt(f.name) +
                '">' +
                txt(f.name) +
                '</span><small class="meta">' +
                sz(f.size) +
                '</small><button data-rm="' +
                n +
                '" aria-label="移除">' +
                i('X', 16) +
                '</button></div>',
            )
            .join('') || '<p class="hint">尚未选择文件。</p>'
        q('#picked')
          .querySelectorAll('[data-rm]')
          .forEach(
            (b) =>
              (b.onclick = () => {
                added.splice(Number(b.dataset.rm), 1)
                redraw()
              }),
          )
        const has = new Set(added.map(key)),
          remain = old.filter((f) => !has.has(key(f)))
        for (let name of carry) if (!remain.some((f) => f.name === name)) carry.delete(name)
        q('#prev').innerHTML = remain.length
          ? '<div class="field">第 ' +
            v.number +
            ' 版中其余文件</div><p class="dim">勾选即从上版副本沿用，未勾选的只保留在历史里。</p>' +
            remain
              .map(
                (f, n) =>
                  '<label class="fileline"><input type="checkbox" data-keep="' +
                  n +
                  '" ' +
                  (carry.has(f.name) ? 'checked' : '') +
                  '><span class="cut" title="' +
                  txt(f.name) +
                  '">' +
                  txt(f.name) +
                  '</span><small class="meta">' +
                  sz(f.size) +
                  '</small></label>',
              )
              .join('')
          : ''
        q('#prev')
          .querySelectorAll('input')
          .forEach(
            (box) =>
              (box.onchange = () => {
                const name = remain[+box.dataset.keep].name
                box.checked ? carry.add(name) : carry.delete(name)
                counts()
              }),
          )
        function counts() {
          q('#counts').innerHTML =
            '<div class="hint">新选 ' +
            added.length +
            ' 份，沿用 ' +
            carry.size +
            ' 份，本版不包含 ' +
            (remain.length - carry.size) +
            ' 份。</div>'
          q('#reviewBatch').disabled = !(added.length + carry.size)
        }
        counts()
      }
      redraw()
      q('#pick').onclick = () =>
        run(async () => {
          const res = await ask('pick')
          if (res.cancelled) return
          const group = added.concat(res.files)
          if (new Set(group.map(key)).size !== group.length)
            throw Error('选择中有同名文件。请先移除重复项，再重新选择。')
          added = group
          redraw()
        })
      q('#reviewBatch').onclick = () =>
        run(async () => {
          note = q('#verNote').value.trim()
          const res = await ask('plan', args())
          review(res)
        })
    }
    function review(res) {
      const r = res.review
      const lines = r.reasons.map((x) => '<div>' + txt(x) + '</div>').join('')
      const needs = r.affected.length > 0,
        removal = r.removed.length > 0
      const summary =
        '<p class="hint">共 ' +
        res.files.length +
        ' 份 · ' +
        sz(res.files.reduce((s, x) => s + x.size, 0)) +
        '　其中沿用 ' +
        carry.size +
        ' 份</p>'
      modal(
        '确认本批文件',
        summary +
          rows(
            res.files.map((f) => ({
              ...f,
              status: r.affected.includes(f.name)
                ? '须复核'
                : f.carried
                  ? '沿用上版'
                  : r.changed.includes(f.name)
                    ? '新选 / 更新'
                    : '与上版相同',
            })),
          ) +
          (lines ? '<div class="callout"><b>需要核对的关联</b>' + lines + '</div>' : '') +
          (needs
            ? '<label class="field">需说明的文件　' +
              txt(r.affected.join('、')) +
              '<textarea id="reason" maxlength="500" placeholder="推荐返回替换。确认当前文件适用时，需写明核对依据。"></textarea></label>'
            : '') +
          (removal
            ? '<label class="flex confirm"><input type="checkbox" id="acceptRemoval">本版不再包含 ' +
              txt(r.removed.join('、')) +
              '。上版不变。</label>'
            : '') +
          '<p class="hint">校验文件内容和已知引用关系，不自动核实文稿中的数字。仅留存，不外发。</p>',
        '<button type="button" id="backToList" class="minor">返回选择</button><button id="commitSave" class="primary">确认留存</button>',
      )
      const check = () =>
        (q('#commitSave').disabled =
          (needs && !q('#reason').value.trim()) || (removal && !q('#acceptRemoval').checked))
      if (needs) q('#reason').oninput = check
      if (removal) q('#acceptRemoval').onchange = check
      check()
      q('#backToList').onclick = edit
      q('#commitSave').onclick = () =>
        run(async () => {
          await ask('save', {
            ...args(),
            planID: res.planID,
            confirmation: q('#reason')?.value.trim() || '',
            confirmRemoval: !!q('#acceptRemoval')?.checked,
          })
          ui.panel.close()
          route('detail', p.id, 'files', false)
          flash(
            '已留存第 ' +
              last(ui.current()).number +
              ' 版，共 ' +
              (added.length + carry.size) +
              ' 份，其中沿用 ' +
              carry.size +
              ' 份。',
          )
        })
    }
    edit()
  }
  return { links, save }
}
