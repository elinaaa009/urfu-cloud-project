(function () {
  var params = new URLSearchParams(window.location.search);
  var API = (params.get("api") !== null ? params.get("api") : window.APP_CONFIG.API_BASE).replace(/\/$/, "");

  var listEl = document.getElementById("task-list");
  var statusEl = document.getElementById("status");
  var form = document.getElementById("task-form");

  function setStatus(msg, isError) {
    statusEl.textContent = msg || "";
    statusEl.className = isError ? "error" : "";
  }

  function request(method, path, body) {
    var opts = { method: method, headers: {} };
    if (body !== undefined) {
      opts.headers["Content-Type"] = "application/json";
      opts.body = JSON.stringify(body);
    }
    return fetch(API + path, opts).then(function (r) {
      if (r.status === 204) return null;
      return r.json().then(function (data) {
        if (!r.ok) throw new Error(data.error || ("Ошибка " + r.status));
        return data;
      });
    });
  }

  function render(tasks) {
    listEl.textContent = "";
    if (!tasks.length) {
      var empty = document.createElement("div");
      empty.className = "empty";
      empty.textContent = "Пока нет задач. Добавьте первую.";
      listEl.appendChild(empty);
      return;
    }
    tasks.forEach(function (t) {
      var li = document.createElement("li");

      var info = document.createElement("div");
      info.className = "info";
      var title = document.createElement("strong");
      title.textContent = t.title;
      var desc = document.createElement("span");
      desc.textContent = t.description || "без описания";
      info.appendChild(title);
      info.appendChild(desc);

      var actions = document.createElement("div");
      actions.className = "actions";

      var edit = document.createElement("button");
      edit.className = "secondary";
      edit.textContent = "Изменить";
      edit.addEventListener("click", function () {
        var newTitle = window.prompt("Новое название задачи:", t.title);
        if (newTitle === null || !newTitle.trim()) return;
        request("PUT", "/api/tasks/" + t.id, { title: newTitle.trim() })
          .then(load).catch(function (e) { setStatus(e.message, true); });
      });

      var del = document.createElement("button");
      del.className = "danger";
      del.textContent = "Удалить";
      del.addEventListener("click", function () {
        request("DELETE", "/api/tasks/" + t.id)
          .then(load).catch(function (e) { setStatus(e.message, true); });
      });

      actions.appendChild(edit);
      actions.appendChild(del);
      li.appendChild(info);
      li.appendChild(actions);
      listEl.appendChild(li);
    });
  }

  function load() {
    return request("GET", "/api/tasks")
      .then(function (tasks) { render(tasks); setStatus(""); })
      .catch(function (e) { setStatus("Не удалось загрузить список: " + e.message, true); });
  }

  form.addEventListener("submit", function (ev) {
    ev.preventDefault();
    var title = document.getElementById("title").value.trim();
    var description = document.getElementById("description").value.trim();
    if (!title) return;
    request("POST", "/api/tasks", { title: title, description: description })
      .then(function () { form.reset(); return load(); })
      .catch(function (e) { setStatus(e.message, true); });
  });

  load();
})();
