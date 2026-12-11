(() => {
  'use strict';
  const fields = {
    firstName: ['First name', 'Avery'], lastName: ['Last name', 'Morgan'],
    fullName: ['Full name', 'Avery Morgan'], company: ['Company', 'Acme'],
    role: ['Role', 'Designer'], geo: ['GEO', 'United Kingdom, London']
  };
  const allowedCss = new Set(['color','background-color','font-family','font-size','font-weight','font-style','text-decoration','text-align','line-height','letter-spacing','vertical-align','white-space','width','max-width','height','min-height','padding','padding-top','padding-right','padding-bottom','padding-left','margin','margin-top','margin-right','margin-bottom','margin-left','border','border-top','border-bottom','border-left','border-right','border-color','border-width','border-style','border-radius','border-collapse','border-spacing','display']);
  function clean(html, allowFields) {
    const parsed = document.createElement('div');
    parsed.innerHTML = DOMPurify.sanitize(html, {USE_PROFILES: {html: true}, FORBID_TAGS: ['style','form','input','button','iframe','video','audio','svg','math'], FORBID_ATTR: ['srcset']});
    for (const el of parsed.querySelectorAll('*')) {
      if (el.hasAttribute('style')) {
        const style = el.style; const keep = [];
        for (let i=0; i<style.length; i++) {
          const name = style[i], value = style.getPropertyValue(name);
          if (allowedCss.has(name) && !/url\s*\(|expression\s*\(|@import|javascript:|behavior/i.test(value)) keep.push(name + ':' + value);
        }
        if (keep.length) el.setAttribute('style', keep.join(';')); else el.removeAttribute('style');
      }
      for (const name of ['src','href']) {
        const value = el.getAttribute(name);
        if (value && !/^(https?:|mailto:|tel:|#)/i.test(value.trim()) && !(name === 'src' && /^data:image\/(png|jpeg|gif|webp);base64,/i.test(value.trim()))) el.removeAttribute(name);
      }
      el.removeAttribute('id'); el.removeAttribute('class');
      const key = el.getAttribute('data-template-field');
      if (allowFields && key && fields[key] && el.tagName === 'SPAN') {
        el.replaceWith(badge(key));
      } else {
        el.removeAttribute('data-template-field'); el.removeAttribute('contenteditable');
      }
    }
    return parsed.innerHTML;
  }
  function badge(key) {
    const node = document.createElement('span');
    node.setAttribute('data-template-field', key); node.setAttribute('contenteditable','false');
    node.style.cssText='display:inline-block;background-color:#eee7ff;color:#7048c7;font-weight:bold;padding:2px 6px;border-radius:5px';
    node.textContent = fields[key][0]; return node;
  }
  function parts(root) {
    let out = [], buffer = '';
    function flush(){ if(buffer){out.push({type:'text',value:buffer});buffer='';} }
    function walk(node) {
      if(node.nodeType === Node.TEXT_NODE){buffer+=node.nodeValue;return;}
      if(node.nodeType !== Node.ELEMENT_NODE)return;
      const key=node.getAttribute('data-template-field');
      if(key && fields[key]){flush();out.push({type:'field',key});return;}
      if(node.tagName==='BR'){buffer+='\n';return;}
      const block=/^(P|DIV|H[1-6]|LI|TR)$/.test(node.tagName);
      if(block && buffer && !buffer.endsWith('\n'))buffer+='\n';
      for(const c of node.childNodes)walk(c);
      if(block && buffer && !buffer.endsWith('\n'))buffer+='\n';
    }
    for(const node of root.childNodes)walk(node);flush();return out;
  }
  window.masteryRich = {
    setup(el, html, changed) {
      el.contentEditable='true'; el.setAttribute('role','textbox'); el.setAttribute('aria-multiline','true');
      el.style.cssText='box-sizing:border-box;width:100%;height:100%;overflow:auto;background:white;border:1px solid #aaa2b5;border-radius:4px;padding:14px;font:14px Arial,sans-serif;line-height:1.5;overflow-wrap:anywhere;white-space:normal';
      el.innerHTML=clean(html,true); let savedRange=null;
      function remember(){const s=window.getSelection(); if(s && s.rangeCount && el.contains(s.anchorNode) && el.contains(s.focusNode)) savedRange=s.getRangeAt(0).cloneRange();}
      function notify(){remember();changed(JSON.stringify({html:clean(el.innerHTML,true),parts:parts(el)}));}
      el.addEventListener('keyup',remember); el.addEventListener('mouseup',remember); el.addEventListener('input',notify);
      el.addEventListener('paste', e => {
        const html=e.clipboardData && e.clipboardData.getData('text/html');
        if(html){e.preventDefault();document.execCommand('insertHTML',false,clean(html,false)); notify(); return;}
        const image = Array.from(e.clipboardData?.files || []).find(f => /^image\/(png|jpeg|gif|webp)$/.test(f.type));
        if (image) {
          e.preventDefault();
          if (image.size > 400000) { alert('This image is too large to paste. Use an image URL or a smaller image.'); return; }
          const reader = new FileReader();
          reader.onload = () => { el.focus(); document.execCommand('insertHTML',false,'<img alt="" src="'+reader.result+'">'); notify(); };
          reader.readAsDataURL(image);
        }

      });
      el.addEventListener('drop', e => { e.preventDefault(); const html = e.dataTransfer?.getData('text/html'); const text = e.dataTransfer?.getData('text/plain'); if (html) document.execCommand('insertHTML', false, clean(html,false)); else if (text) document.execCommand('insertText', false, text); notify(); });
      el.addEventListener('click',e=>{ if(e.target.closest('a')) e.preventDefault(); });
      el.masteryInsert = key => {
        if(!fields[key])return; el.focus();
        const selection=window.getSelection();
        if(savedRange){selection.removeAllRanges();selection.addRange(savedRange);}
        else {const r=document.createRange();r.selectNodeContents(el);r.collapse(false);selection.removeAllRanges();selection.addRange(r);}
        const range=selection.getRangeAt(0);range.deleteContents();const chip=badge(key);range.insertNode(chip);range.setStartAfter(chip);range.collapse(true);selection.removeAllRanges();selection.addRange(range);notify();
      };
    },
    insert(el,key){el.masteryInsert(key);},
    preview(el,html){
      el.style.cssText='box-sizing:border-box;width:100%;height:100%;overflow:auto;overflow-wrap:anywhere;font:14px Arial,sans-serif;line-height:1.5';
      el.innerHTML=clean(html,true);
      for(const node of el.querySelectorAll('[data-template-field]')){const key=node.getAttribute('data-template-field');node.replaceWith(document.createTextNode(fields[key][1]));}
      for(const a of el.querySelectorAll('a')) a.addEventListener('click',e=>e.preventDefault());
    }
  };
})();
