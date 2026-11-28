/* Noviz AI chat UI for Business Central (plain JavaScript, no libraries).
 * Same behaviour and look as the Noviz AI ERPNext plugin chat.
 *
 * Business Central calls the global functions below (ShowWelcome,
 * AddAgentMessage, AddErrorMessage, SetBusy); the UI calls back into AL with
 * Microsoft.Dynamics.NAV.InvokeExtensibilityMethod:
 *   SendPrompt(text)   a question, or a suggested next step that needs the AI
 *   NextPage(query)    a "Show more" button that already carries the exact next call
 *   NewConversation()  start over
 * The question and the "thinking" indicator are shown at once in the browser,
 * because AL only answers once the whole question is done.
 */
var NovizChat = (function () {
  var list, input, sendBtn, newBtn, plusBtn, menu, busy = false, stopThinking = null;
  var MENU_ICONS = { approvals: "⏳", mail: "✉️", notifications: "🔔" };

  var THINKING_STAGES = [
    "Thinking…",
    "Fetching your Business Central data…",
    "Reasoning over the results…",
    "Checking the numbers…",
    "Putting your answer together…"
  ];

  var LOGO_SVG =
    '<svg class="nz-logo" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" ' +
    'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' +
    '<path d="M12 3l1.9 4.6L18.5 9.5l-4.6 1.9L12 16l-1.9-4.6L5.5 9.5l4.6-1.9z"/>' +
    '<path d="M19 15l.8 1.9 1.9.8-1.9.8L19 20.4l-.8-1.9-1.9-.8 1.9-.8z"/></svg>';

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined) e.textContent = text;
    return e;
  }

  function escapeHtml(s) {
    return String(s).replace(/[&<>"']/g, function (c) {
      return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
    });
  }

  // Small, safe markdown: escape first, then **bold**, `code`, bullets, line breaks.
  function renderMarkdown(text) {
    var lines = escapeHtml(text || "").split(/\r?\n/);
    var out = [], inList = false;
    lines.forEach(function (line) {
      var m = line.match(/^\s*[-*]\s+(.*)$/);
      if (m) {
        if (!inList) { out.push("<ul>"); inList = true; }
        out.push("<li>" + inline(m[1]) + "</li>");
      } else {
        if (inList) { out.push("</ul>"); inList = false; }
        if (line.trim() !== "") out.push("<p>" + inline(line) + "</p>");
      }
    });
    if (inList) out.push("</ul>");
    return out.join("");
  }

  function inline(s) {
    return s.replace(/\*\*(.+?)\*\*/g, "<strong>$1</strong>").replace(/`([^`]+)`/g, "<code>$1</code>");
  }

  // The relay's HTML (tables, cards, charts) is server-rendered and escaped;
  // scripts and inline event handlers are still stripped before showing it.
  function sanitize(html) {
    var tpl = document.createElement("template");
    tpl.innerHTML = html || "";
    tpl.content.querySelectorAll("script, iframe, object, embed").forEach(function (n) { n.remove(); });
    tpl.content.querySelectorAll("*").forEach(function (n) {
      Array.prototype.slice.call(n.attributes).forEach(function (a) {
        if (/^on/i.test(a.name)) n.removeAttribute(a.name);
        if ((a.name === "href" || a.name === "src") && /^\s*javascript:/i.test(a.value)) n.removeAttribute(a.name);
      });
    });
    return tpl.innerHTML;
  }

  function scrollDown() { list.scrollTop = list.scrollHeight; }

  function addBubble(cls, html) {
    var b = el("div", "nz-msg " + cls);
    b.innerHTML = html;
    list.appendChild(b);
    scrollDown();
    return b;
  }

  // The answer bubble starts as a staged "thinking" indicator; the stages are
  // the phases a question really passes through, shown on a timer.
  function startThinking() {
    var bubble = addBubble("nz-agent nz-pending", "");
    var wrap = el("span", "nz-thinking");
    wrap.appendChild(el("span", "nz-thinking-dot"));
    var label = el("span", "nz-thinking-label", THINKING_STAGES[0]);
    wrap.appendChild(label);
    bubble.appendChild(wrap);
    var i = 0;
    var timer = setInterval(function () {
      i = (i + 1) % THINKING_STAGES.length;
      label.style.opacity = 0;
      setTimeout(function () { label.textContent = THINKING_STAGES[i]; label.style.opacity = 1; }, 200);
    }, 2600);
    return function () { clearInterval(timer); };
  }

  function pendingBubble() { return list.querySelector(".nz-pending"); }

  function setBusy(on) {
    busy = !!on;
    sendBtn.disabled = busy;
    newBtn.disabled = busy;
    plusBtn.disabled = busy;
    if (busy) closeMenu();
    input.disabled = busy;
    if (busy && !stopThinking) {
      stopThinking = startThinking();
    } else if (!busy) {
      if (stopThinking) { stopThinking(); stopThinking = null; }
      var p = pendingBubble();
      if (p) p.remove();
      input.focus();
    }
  }

  function send(text, showAsUser) {
    text = (text || "").trim();
    if (!text || busy) return;
    if (showAsUser !== false) addBubble("nz-user", escapeHtml(text));
    input.value = "";
    input.style.height = "";
    setBusy(true);
    Microsoft.Dynamics.NAV.InvokeExtensibilityMethod("SendPrompt", [text]);
  }

  // A "Show more" button carries the exact next call ({tool, args}), so it
  // goes straight to the relay's next page without asking the AI again.
  function nextPage(btn) {
    if (busy) return;
    var query = btn.getAttribute("data-query");
    try { JSON.parse(query); } catch (e) { return send(btn.getAttribute("data-action"), true); }
    setBusy(true);
    Microsoft.Dynamics.NAV.InvokeExtensibilityMethod("NextPage", [query]);
  }

  // Export PDF prints just this answer (the browser's own save as PDF).
  function printOnly(msg) {
    msg.classList.add("nz-print-this");
    var cleanup = function () {
      msg.classList.remove("nz-print-this");
      window.removeEventListener("afterprint", cleanup);
    };
    window.addEventListener("afterprint", cleanup);
    window.print();
  }

  function openMenu() { if (busy) return; menu.hidden = false; plusBtn.setAttribute("aria-expanded", "true"); }
  function closeMenu() { if (!menu) return; menu.hidden = true; plusBtn.setAttribute("aria-expanded", "false"); }

  // The relay's + menu items: an item this ERP answers sends its prompt; one
  // it cannot shows its empty answer ("No emails.").
  function setChatMenu(itemsJson) {
    var items = [];
    try { items = JSON.parse(itemsJson || "[]"); } catch (e) { items = []; }
    menu.innerHTML = "";
    items.forEach(function (it) {
      var item = el("button", "nz-menu-item");
      item.type = "button";
      item.setAttribute("role", "menuitem");
      item.appendChild(el("span", "nz-menu-icon", MENU_ICONS[it.id] || "•"));
      item.appendChild(el("span", "", it.label));
      item.onclick = function () {
        closeMenu();
        if (busy) return;
        if (it.prompt) return send(it.prompt);
        addBubble("nz-user", escapeHtml(it.label));
        addBubble("nz-agent", renderMarkdown(it.empty || ""));
        scrollDown();
      };
      menu.appendChild(item);
    });
    plusBtn.hidden = !items.length;
  }

  function onListClick(e) {
    var t = e.target;
    var nextBtn = t.closest(".erp-agent-next-page[data-query]");
    if (nextBtn) { e.preventDefault(); return nextPage(nextBtn); }
    var actionBtn = t.closest("button[data-action]");
    if (actionBtn) { e.preventDefault(); return send(actionBtn.getAttribute("data-action"), actionBtn.getAttribute("data-hidden") !== "1"); }
    var printBtn = t.closest(".nz-print-export");
    if (printBtn) { e.preventDefault(); return printOnly(printBtn.closest(".nz-msg")); }
    var reportLink = t.closest('a[href^="nvz-report:"]');
    if (reportLink) { e.preventDefault(); return Microsoft.Dynamics.NAV.InvokeExtensibilityMethod("DownloadReport", [decodeURIComponent(reportLink.getAttribute("href").slice("nvz-report:".length))]); }
    var pdfBtn = t.closest("[data-doc-pdf]");
    if (pdfBtn) { e.preventDefault(); return Microsoft.Dynamics.NAV.InvokeExtensibilityMethod("DownloadDocument", [Number(pdfBtn.getAttribute("data-doc-pdf"))]); }
    var openBtn = t.closest("[data-doc-open]");
    if (openBtn) { e.preventDefault(); return Microsoft.Dynamics.NAV.InvokeExtensibilityMethod("OpenDocument", [Number(openBtn.getAttribute("data-doc-open"))]); }
  }

  function init(container) {
    var root = el("div", "nz-root");

    var header = el("div", "nz-header");
    header.insertAdjacentHTML("beforeend", LOGO_SVG);
    var text = el("div", "nz-header-text");
    text.appendChild(el("div", "nz-title", "Noviz AI"));
    text.appendChild(el("div", "nz-subtitle", "AI agent for your Business Central data"));
    header.appendChild(text);
    newBtn = el("button", "nz-new", "New conversation");
    newBtn.type = "button";
    newBtn.onclick = function () {
      if (busy) return;
      list.innerHTML = "";
      Microsoft.Dynamics.NAV.InvokeExtensibilityMethod("NewConversation", []);
    };
    header.appendChild(newBtn);
    // Support: a ticket for Noviz support (support.js), in place of the chat.
    var supportBtn = el("button", "nz-new", "Support");
    supportBtn.type = "button";
    header.appendChild(supportBtn);
    var support = createSupportView(NovizSupportBridge.api);

    list = el("div", "nz-list");
    list.addEventListener("click", onListClick);

    // The composer: one rounded bar with +, the text box and a round send
    // button (ChatGPT style, the same in every Noviz AI app). The + menu holds
    // the relay's items (Approvals, Mail, ...), set by SetChatMenu.
    var composer = el("div", "nz-composer");
    input = el("textarea", "nz-input");
    input.rows = 1;
    input.placeholder = "Ask about your Business Central data…";
    input.addEventListener("keydown", function (e) {
      if (e.key === "Enter" && !e.shiftKey) { e.preventDefault(); send(input.value); }
    });
    // One line to start; grows with the text up to the CSS max-height.
    input.addEventListener("input", function () { input.style.height = "auto"; input.style.height = input.scrollHeight + "px"; });
    sendBtn = el("button", "nz-send", "↑");
    sendBtn.type = "button";
    sendBtn.title = "Send";
    sendBtn.setAttribute("aria-label", "Send");
    sendBtn.onclick = function () { send(input.value); };
    menu = el("div", "nz-menu");
    menu.hidden = true;
    menu.setAttribute("role", "menu");
    plusBtn = el("button", "nz-plus", "+");
    plusBtn.type = "button";
    plusBtn.title = "More";
    plusBtn.setAttribute("aria-label", "More");
    plusBtn.setAttribute("aria-haspopup", "menu");
    plusBtn.setAttribute("aria-expanded", "false");
    plusBtn.hidden = true;
    plusBtn.onclick = function () { if (menu.hidden) openMenu(); else closeMenu(); };
    document.addEventListener("click", function (e) { if (!menu.hidden && !composer.contains(e.target)) closeMenu(); });
    document.addEventListener("keydown", function (e) { if (e.key === "Escape") closeMenu(); });
    composer.appendChild(menu);
    composer.appendChild(plusBtn);
    composer.appendChild(input);
    composer.appendChild(sendBtn);

    supportBtn.onclick = function () {
      var toSupport = support.element.hidden;
      support.element.hidden = !toSupport;
      list.hidden = toSupport;
      composer.hidden = toSupport;
      newBtn.hidden = toSupport;
      supportBtn.textContent = toSupport ? "Chat" : "Support";
      if (toSupport) support.open();
    };

    root.appendChild(header);
    root.appendChild(support.element);
    root.appendChild(list);
    root.appendChild(composer);
    container.appendChild(root);
  }

  return {
    init: init,
    showWelcome: function (message) {
      addBubble("nz-agent", renderMarkdown(message));
    },
    addAgentMessage: function (reply, html) {
      setBusy(false);
      var b = addBubble("nz-agent", renderMarkdown(reply));
      if (html) {
        b.insertAdjacentHTML("beforeend", sanitize(html));
        var exp = el("button", "nz-export nz-print-export", "Export PDF");
        exp.type = "button";
        b.appendChild(exp);
      }
      scrollDown();
    },
    // Download PDF (the record's Business Central document report) and Open in
    // Business Central, under the last answer.
    addDocumentActions: function (key, canDownloadPdf) {
      var msgs = list.querySelectorAll(".nz-agent:not(.nz-pending)");
      var b = msgs[msgs.length - 1];
      if (!b) return;
      if (canDownloadPdf) {
        var pdf = el("button", "nz-export nz-doc-download", "Download PDF");
        pdf.type = "button";
        pdf.setAttribute("data-doc-pdf", String(key));
        b.appendChild(pdf);
      }
      var open = el("button", "nz-export", "Open in Business Central");
      open.type = "button";
      open.setAttribute("data-doc-open", String(key));
      b.appendChild(open);
      scrollDown();
    },
    addErrorMessage: function (message) {
      setBusy(false);
      addBubble("nz-agent nz-error", escapeHtml(message));
    },
    setBusy: setBusy,
    setChatMenu: setChatMenu
  };
})();

// Entry points Business Central calls (names match the controladdin procedures).
function ShowWelcome(message) { NovizChat.showWelcome(message); }
function AddAgentMessage(reply, html) { NovizChat.addAgentMessage(reply, html); }
function AddErrorMessage(message) { NovizChat.addErrorMessage(message); }
function SetBusy(busy) { NovizChat.setBusy(busy); }
function SetChatMenu(itemsJson) { NovizChat.setChatMenu(itemsJson); }
function AddDocumentActions(key, canDownloadPdf) { NovizChat.addDocumentActions(key, canDownloadPdf); }
