/* Noviz AI chat UI for Business Central (plain JavaScript, no libraries).
 *
 * Business Central calls the global functions below (ShowWelcome,
 * AddAgentMessage, AddErrorMessage, SetBusy); the UI calls back into AL with
 * Microsoft.Dynamics.NAV.InvokeExtensibilityMethod("SendPrompt" | "NewConversation").
 * The user's own message and the "working" indicator are shown immediately in
 * the browser, because AL's replies only arrive once the whole question is done.
 */
var NovizChat = (function () {
  var root, list, input, sendBtn, busy = false;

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
        out.push(line.trim() === "" ? "<br>" : "<p>" + inline(line) + "</p>");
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

  function setBusy(on) {
    busy = !!on;
    sendBtn.disabled = busy;
    input.disabled = busy;
    var t = list.querySelector(".nz-typing");
    if (busy && !t) {
      t = el("div", "nz-msg nz-agent nz-typing");
      t.innerHTML = "<span></span><span></span><span></span>";
      list.appendChild(t);
      scrollDown();
    } else if (!busy && t) {
      t.remove();
      input.focus();
    }
  }

  function send(text, showAsUser) {
    text = (text || "").trim();
    if (!text || busy) return;
    if (showAsUser !== false) addBubble("nz-user", escapeHtml(text).replace(/\n/g, "<br>"));
    input.value = "";
    setBusy(true);
    Microsoft.Dynamics.NAV.InvokeExtensibilityMethod("SendPrompt", [text]);
  }

  // Suggested next steps in the relay's HTML are buttons with data-action:
  // clicking one asks that as the next question.
  function onListClick(e) {
    var btn = e.target.closest ? e.target.closest("button[data-action]") : null;
    if (!btn) return;
    e.preventDefault();
    send(btn.getAttribute("data-action"), btn.getAttribute("data-hidden") !== "1");
  }

  function init(container) {
    root = el("div", "nz-root");
    var header = el("div", "nz-header");
    var title = el("div", "nz-title", "Noviz AI");
    var newBtn = el("button", "nz-new", "New conversation");
    newBtn.type = "button";
    newBtn.onclick = function () {
      if (busy) return;
      list.innerHTML = "";
      Microsoft.Dynamics.NAV.InvokeExtensibilityMethod("NewConversation", []);
    };
    header.appendChild(title);
    header.appendChild(newBtn);

    list = el("div", "nz-list");
    list.addEventListener("click", onListClick);

    var composer = el("div", "nz-composer");
    input = el("textarea", "nz-input");
    input.rows = 2;
    input.placeholder = "Ask about your Business Central data...";
    input.addEventListener("keydown", function (e) {
      if (e.key === "Enter" && !e.shiftKey) { e.preventDefault(); send(input.value); }
    });
    sendBtn = el("button", "nz-send", "Send");
    sendBtn.type = "button";
    sendBtn.onclick = function () { send(input.value); };
    composer.appendChild(input);
    composer.appendChild(sendBtn);

    root.appendChild(header);
    root.appendChild(list);
    root.appendChild(composer);
    container.appendChild(root);
  }

  return {
    init: init,
    showWelcome: function (titleText, subtitle) {
      addBubble("nz-agent nz-welcome", "<strong>" + escapeHtml(titleText) + "</strong><p>" + escapeHtml(subtitle) + "</p>");
    },
    addAgentMessage: function (reply, html) {
      setBusy(false);
      var body = renderMarkdown(reply);
      if (html) body += '<div class="nz-html">' + sanitize(html) + "</div>";
      addBubble("nz-agent", body);
    },
    addErrorMessage: function (message) {
      setBusy(false);
      addBubble("nz-agent nz-error", escapeHtml(message));
    },
    setBusy: setBusy
  };
})();

// Entry points Business Central calls (names match the controladdin procedures).
function ShowWelcome(title, subtitle) { NovizChat.showWelcome(title, subtitle); }
function AddAgentMessage(reply, html) { NovizChat.addAgentMessage(reply, html); }
function AddErrorMessage(message) { NovizChat.addErrorMessage(message); }
function SetBusy(busy) { NovizChat.setBusy(busy); }
