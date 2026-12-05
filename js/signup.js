// Progressive enhancement for the mailing-list form: send it in the background and show the
// answer on the page. Without JavaScript the form posts directly to Brevo.
document.querySelectorAll('form.signup').forEach(function (form) {
  if (form.action.indexOf('sibforms.com') < 0) return;   // placeholder not replaced yet
  var status = form.querySelector('.signup-status');
  form.addEventListener('submit', function (e) {
    e.preventDefault();
    var button = form.querySelector('button[type=submit]');
    button.disabled = true;
    fetch(form.action, { method: 'POST', body: new URLSearchParams(new FormData(form)) })
      .then(function (r) { return r.json(); })
      .then(function (d) { if (d && d.success) done(); else failed(); })
      .catch(failed);
    function failed() {
      status.textContent = status.dataset.fehler;
      status.hidden = false;
      button.disabled = false;
    }
    // Success: hide the input fields and put the confirmation in their place (see .signup.done in site.css)
    function done() {
      status.textContent = status.dataset.ok;
      status.hidden = false;
      form.querySelector('input[type=email]').disabled = true;
      form.classList.add('done');
      status.tabIndex = -1;
      status.focus();
    }
  });
});
