(function () {
  'use strict';

  const SUPABASE_URL = 'https://kqjqqaqucsbwvlaourqy.supabase.co';
  const SUPABASE_PUBLISHABLE_KEY =
    'sb_publishable_xALekfH8optKoUUZkokBFQ_s0rzdW11';
  const API_URL = SUPABASE_URL + '/functions/v1/admin-dashboard-api';
  const SESSION_STORAGE_KEY = 'rafiq_admin_session_v1';

  const ROUTE_LABELS = {
    none: 'بدون وجهة (إشعار عام فقط)',
    friday_sunan: 'سنن يوم الجمعة',
    surah_kahf: 'سورة الكهف',
    surah_mulk: 'سورة الملك',
    quran: 'القرآن الكريم',
    tasbeeh: 'السبحة الإلكترونية وتحدي المليون',
    community: 'خواطر الخير والمجتمع',
    adhkar_morning: 'أذكار الصباح',
    adhkar_evening: 'أذكار المساء',
    athkar_auto_morning: 'نافذة أذكار الصباح العائمة',
    athkar_auto_evening: 'نافذة أذكار المساء العائمة',
    radio: 'إذاعة القرآن الكريم',
    happiness_jar: 'برطمان السعادة',
    qibla: 'اتجاه القبلة',
    statistics: 'الإحصائيات والختمة',
    services: 'الخدمات الإسلامية',
    settings: 'الإعدادات',
    settings_account: 'إعدادات الحساب والتوثيق',
    dhikr_garden: 'بستان الذكر',
    videos: 'فيديوهات إسلامية',
  };

  const TAB_OPTIONS = [
    { key: 'show_ibadat', label: 'العبادات' },
    { key: 'show_services', label: 'الخدمات' },
    { key: 'show_community', label: 'خواطر الخير' },
    { key: 'show_garden', label: 'بستان الذكر' },
    { key: 'show_videos', label: 'فيديوهات' },
  ];

  const GARDEN_ELEMENTS = [
    { key: 'palms', col: 'palms_count', label: '🌴 النخل' },
    { key: 'trees', col: 'trees_count', label: '🌳 الشجر' },
    { key: 'roses', col: 'salawat_roses_count', label: '🌹 الورد' },
    { key: 'treasures', col: 'treasures_count', label: '💎 الكنوز' },
    { key: 'palaces', col: 'palaces_count', label: '🏰 القصور' },
    { key: 'rivers', col: 'morning_evening_completions', label: '🏞️ إجمالي الأنهار' },
    { key: 'challenge_rivers', col: 'challenge_rivers_count', label: '🌊 أنهار التحدي' },
    { key: 'lanterns', col: 'night_lanterns_count', label: '🏮 قناديل الليل' },
    { key: 'kahf', col: 'kahf_completions_count', label: '🕌 نور الكهف' },
  ];

  const TAB_TITLES = {
    overview: {
      title: 'النظرة العامة',
      subtitle: 'متابعة شاملة لحظية للتطبيق والخدمات',
    },
    errors: {
      title: 'مركز الأخطاء الصامتة',
      subtitle: 'رصد أعطال الأجهزة وتصدير التقارير للمساعد الذكي',
    },
    gardens: {
      title: 'إدارة بستان الذاكرين',
      subtitle: 'تعديل الأرصدة، الإخفاء التمويهي، وحظر التكرار السريع',
    },
    community: {
      title: 'مراجعة خواطر الخير',
      subtitle: 'الطلبات المعلقة، البلاغات، والنشر التلقائي بالإشعار',
    },
    notifications: {
      title: 'الإشعارات والشريط السفلي',
      subtitle: 'إرسال الإشعارات، إحصائيات النقر، والتحكم في تبويبات التطبيق',
    },
    circles: {
      title: 'حلقات الصدقة والذكر',
      subtitle: 'متابعة الحلقات الجماعية وإدارة حظر المشاركين',
    },
  };

  const state = {
    token: null,
    expiresAt: null,
    activeTab: 'overview',
    otpCooldownUntil: 0,
    otpTimerId: null,
    errors: { status: 'open', severity: 'all', search: '', items: [], total: 0 },
    gardens: { filter: 'all_time', search: '', items: [], total: 0 },
    community: { filter: 'pending', search: '', items: [], counts: { pending: 0, reported: 0 } },
    notifications: { items: [], total: 0, tabs: null },
    circles: { view: 'circles', search: '', items: [], total: 0 },
    overviewData: null,
  };

  const el = {
    loginView: document.getElementById('login-view'),
    appView: document.getElementById('app-view'),
    loginAlert: document.getElementById('login-alert'),
    requestOtpBtn: document.getElementById('request-otp-btn'),
    otpForm: document.getElementById('otp-form'),
    otpInput: document.getElementById('otp-input'),
    verifyOtpBtn: document.getElementById('verify-otp-btn'),
    sidebar: document.getElementById('sidebar'),
    sidebarBackdrop: document.getElementById('sidebar-backdrop'),
    openSidebarBtn: document.getElementById('open-sidebar-btn'),
    closeSidebarBtn: document.getElementById('close-sidebar-btn'),
    logoutBtn: document.getElementById('logout-btn'),
    refreshBtn: document.getElementById('refresh-btn'),
    pageTitle: document.getElementById('page-title'),
    pageSubtitle: document.getElementById('page-subtitle'),
    sessionExpiryLabel: document.getElementById('session-expiry-label'),
    mainContent: document.getElementById('main-content'),
    navBadgeErrors: document.getElementById('nav-badge-errors'),
    navBadgeCommunity: document.getElementById('nav-badge-community'),
    toastContainer: document.getElementById('toast-container'),
    modalOverlay: document.getElementById('modal-overlay'),
    modalTitle: document.getElementById('modal-title'),
    modalBody: document.getElementById('modal-body'),
    modalFooter: document.getElementById('modal-footer'),
    modalCloseBtn: document.getElementById('modal-close-btn'),
  };

  function escapeHtml(value) {
    return String(value == null ? '' : value)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function formatNumber(n) {
    return Number(n || 0).toLocaleString('en-US');
  }

  function formatDateCairo(iso) {
    if (!iso) return '—';
    const d = new Date(iso);
    if (Number.isNaN(d.getTime())) return '—';
    try {
      return new Intl.DateTimeFormat('ar-EG', {
        timeZone: 'Africa/Cairo',
        year: 'numeric',
        month: '2-digit',
        day: '2-digit',
        hour: '2-digit',
        minute: '2-digit',
      }).format(d);
    } catch (_) {
      return d.toISOString().slice(0, 16).replace('T', ' ');
    }
  }

  function showToast(message, isError) {
    const node = document.createElement('div');
    node.className = 'toast' + (isError ? ' error' : '');
    node.textContent = message;
    el.toastContainer.appendChild(node);
    setTimeout(function () {
      node.remove();
    }, 3600);
  }

  function showLoginAlert(message, isSuccess) {
    el.loginAlert.textContent = message;
    el.loginAlert.className = 'alert ' + (isSuccess ? 'alert-success' : 'alert-error');
  }

  function hideLoginAlert() {
    el.loginAlert.className = 'alert hidden';
    el.loginAlert.textContent = '';
  }

  function saveSession(token, expiresAt) {
    state.token = token;
    state.expiresAt = expiresAt;
    try {
      localStorage.setItem(
        SESSION_STORAGE_KEY,
        JSON.stringify({ token: token, expiresAt: expiresAt }),
      );
    } catch (_) {}
  }

  function clearSession() {
    state.token = null;
    state.expiresAt = null;
    try {
      localStorage.removeItem(SESSION_STORAGE_KEY);
    } catch (_) {}
  }

  function loadStoredSession() {
    try {
      const raw = localStorage.getItem(SESSION_STORAGE_KEY);
      if (!raw) return false;
      const parsed = JSON.parse(raw);
      if (!parsed || !parsed.token || !parsed.expiresAt) return false;
      if (Date.parse(parsed.expiresAt) <= Date.now()) {
        clearSession();
        return false;
      }
      state.token = parsed.token;
      state.expiresAt = parsed.expiresAt;
      return true;
    } catch (_) {
      clearSession();
      return false;
    }
  }

  async function copyText(text, successMsg) {
    try {
      await navigator.clipboard.writeText(text);
      showToast(successMsg || 'تم النسخ بنجاح.');
      return;
    } catch (_) {}
    const area = document.createElement('textarea');
    area.value = text;
    area.style.position = 'fixed';
    area.style.opacity = '0';
    document.body.appendChild(area);
    area.select();
    try {
      document.execCommand('copy');
      showToast(successMsg || 'تم النسخ بنجاح.');
    } catch (_) {
      showToast('تعذر النسخ التلقائي، يمكنك التحديد والنسخ يدوياً.', true);
    } finally {
      area.remove();
    }
  }

  async function apiCall(action, payload) {
    const body = Object.assign({ action: action }, payload || {});
    const headers = {
      'Content-Type': 'application/json',
      apikey: SUPABASE_PUBLISHABLE_KEY,
    };
    if (state.token) {
      headers['x-admin-token'] = state.token;
    }

    const res = await fetch(API_URL, {
      method: 'POST',
      headers: headers,
      body: JSON.stringify(body),
    });

    let data = {};
    try {
      data = await res.json();
    } catch (_) {
      data = {};
    }

    if (res.status === 401 && action !== 'verify_otp') {
      clearSession();
      renderAuthSwitch();
      showLoginAlert(data.error || 'انتهت الجلسة، يرجى تسجيل الدخول من جديد.', false);
      throw new Error(data.error || 'Unauthorized');
    }

    if (!res.ok || data.ok === false) {
      throw new Error(data.error || 'حدث خطأ أثناء الاتصال بالخادم (' + res.status + ').');
    }

    return data;
  }

  function renderAuthSwitch() {
    if (state.token) {
      el.loginView.classList.add('hidden');
      el.appView.classList.remove('hidden');
      el.sessionExpiryLabel.textContent = 'صالحة حتى: ' + formatDateCairo(state.expiresAt);
    } else {
      el.appView.classList.add('hidden');
      el.loginView.classList.remove('hidden');
    }
  }

  function updateOtpButtonCooldown() {
    if (state.otpTimerId) {
      clearInterval(state.otpTimerId);
      state.otpTimerId = null;
    }
    function tick() {
      const rem = Math.ceil((state.otpCooldownUntil - Date.now()) / 1000);
      if (rem <= 0) {
        el.requestOtpBtn.disabled = false;
        el.requestOtpBtn.textContent = 'إرسال رمز الدخول إلى تليجرام';
        clearInterval(state.otpTimerId);
        state.otpTimerId = null;
        return;
      }
      el.requestOtpBtn.disabled = true;
      el.requestOtpBtn.textContent = 'إعادة الإرسال بعد ' + rem + ' ث';
    }
    tick();
    state.otpTimerId = setInterval(tick, 1000);
  }

  function setActiveTab(tab) {
    state.activeTab = tab;
    const meta = TAB_TITLES[tab] || TAB_TITLES.overview;
    el.pageTitle.textContent = meta.title;
    el.pageSubtitle.textContent = meta.subtitle;

    document.querySelectorAll('.nav-item').forEach(function (btn) {
      btn.classList.toggle('active', btn.getAttribute('data-tab') === tab);
    });

    closeMobileSidebar();
    loadActiveTab();
  }

  function openMobileSidebar() {
    el.sidebar.classList.add('open');
    el.sidebarBackdrop.classList.remove('hidden');
  }

  function closeMobileSidebar() {
    el.sidebar.classList.remove('open');
    el.sidebarBackdrop.classList.add('hidden');
  }

  function renderLoading() {
    el.mainContent.innerHTML = '<div class="empty-state">جاري تحميل البيانات...</div>';
  }

  function updateNavBadges(stats) {
    if (!stats) return;
    const errCount = Number(stats.errorsOpen || 0);
    el.navBadgeErrors.textContent = String(errCount);
    el.navBadgeErrors.classList.toggle('hidden', errCount <= 0);

    const commCount = Number(stats.communityPending || 0) + Number(stats.communityReports || 0);
    el.navBadgeCommunity.textContent = String(commCount);
    el.navBadgeCommunity.classList.toggle('hidden', commCount <= 0);
  }

  async function loadActiveTab() {
    renderLoading();
    try {
      if (state.activeTab === 'overview') {
        const data = await apiCall('overview');
        state.overviewData = data;
        updateNavBadges(data.stats);
        renderOverview(data);
      } else if (state.activeTab === 'errors') {
        const data = await apiCall('list_errors', {
          status: state.errors.status,
          severity: state.errors.severity,
          search: state.errors.search,
        });
        state.errors.items = data.items || [];
        state.errors.total = data.total || 0;
        renderErrors();
      } else if (state.activeTab === 'gardens') {
        const data = await apiCall('list_gardens', {
          filter: state.gardens.filter,
          search: state.gardens.search,
        });
        state.gardens.items = data.items || [];
        state.gardens.total = data.total || 0;
        renderGardens();
      } else if (state.activeTab === 'community') {
        const data = await apiCall('list_community', {
          filter: state.community.filter,
          search: state.community.search,
        });
        state.community.items = data.items || [];
        state.community.counts = data.counts || { pending: 0, reported: 0 };
        renderCommunity();
      } else if (state.activeTab === 'notifications') {
        const data = await apiCall('list_notifications', {});
        state.notifications.items = data.items || [];
        state.notifications.total = data.total || 0;
        state.notifications.tabs = data.tabs || null;
        renderNotifications();
      } else if (state.activeTab === 'circles') {
        const data = await apiCall('list_circles', {
          view: state.circles.view,
          search: state.circles.search,
        });
        state.circles.items = data.items || [];
        state.circles.total = data.total || 0;
        renderCircles();
      }
    } catch (err) {
      el.mainContent.innerHTML =
        '<div class="alert alert-error">' + escapeHtml(err.message) + '</div>';
    }
  }

  function renderOverview(data) {
    const s = data.stats || {};
    const tabs = data.tabs || {};
    const recentErrors = data.recentErrors || [];
    const recentPending = data.recentPending || [];

    const tabsSummaryHtml = TAB_OPTIONS.map(function (t) {
      const visible = tabs[t.key] !== false;
      return (
        '<div class="toggle-tile">' +
        '<span>' + escapeHtml(t.label) + '</span>' +
        '<span class="badge ' + (visible ? 'badge-active' : 'badge-muted') + '">' +
        (visible ? 'ظاهر' : 'مخفي') +
        '</span></div>'
      );
    }).join('');

    const errorsHtml =
      recentErrors.length === 0
        ? '<p class="muted">لا توجد أعطال مفتوحة حالياً.</p>'
        : recentErrors
            .map(function (err) {
              return (
                '<div class="item-card">' +
                '<div class="item-head">' +
                '<h4 class="item-title">' + escapeHtml(err.title || err.source) + '</h4>' +
                '<span class="badge ' + (err.severity === 'fatal' ? 'badge-fatal' : 'badge-warning') + '">' +
                escapeHtml(err.severity) +
                '</span></div>' +
                '<div class="meta-row">' +
                '<span>المصدر: ' + escapeHtml(err.source) + '</span>' +
                '<span>الأجهزة: ' + formatNumber(err.affected_devices_count) + '</span>' +
                '<span>التكرار: ' + formatNumber(err.occurrences_count) + '</span>' +
                '</div></div>'
              );
            })
            .join('');

    const pendingHtml =
      recentPending.length === 0
        ? '<p class="muted">لا توجد خواطر بانتظار المراجعة.</p>'
        : recentPending
            .map(function (p) {
              return (
                '<div class="item-card">' +
                '<div class="item-head">' +
                '<h4 class="item-title">' + escapeHtml(p.author_name || 'مستخدم') + '</h4>' +
                '<span class="badge badge-pending">معلق</span>' +
                '</div>' +
                '<div class="post-content">' + escapeHtml(p.content) + '</div>' +
                '</div>'
              );
            })
            .join('');

    el.mainContent.innerHTML =
      '<div class="kpi-grid">' +
      '<div class="kpi-card gold"><span class="kpi-label">الأعطال المفتوحة</span><div class="kpi-value">' + formatNumber(s.errorsOpen) + '</div><span class="kpi-sub">خطير (Fatal): ' + formatNumber(s.errorsFatal) + '</span></div>' +
      '<div class="kpi-card"><span class="kpi-label">بساتين الذاكرين</span><div class="kpi-value">' + formatNumber(s.gardensTotal) + '</div><span class="kpi-sub">محظورون حالياً: ' + formatNumber(s.gardensBanned) + '</span></div>' +
      '<div class="kpi-card gold"><span class="kpi-label">خواطر بانتظار المراجعة</span><div class="kpi-value">' + formatNumber(s.communityPending) + '</div><span class="kpi-sub">بلاغات المجتمع: ' + formatNumber(s.communityReports) + '</span></div>' +
      '<div class="kpi-card"><span class="kpi-label">إشعارات نشطة</span><div class="kpi-value">' + formatNumber(s.notificationsActive) + '</div><span class="kpi-sub">الإشعارات الظاهرة للمستخدمين</span></div>' +
      '<div class="kpi-card"><span class="kpi-label">حلقات الذكر النشطة</span><div class="kpi-value">' + formatNumber(s.circlesActive) + '</div><span class="kpi-sub">محظورو الحلقات: ' + formatNumber(s.circleBansActive) + '</span></div>' +
      '</div>' +
      '<div class="card"><div class="card-header"><h3 class="card-title">حالة تبويبات الشريط السفلي في التطبيق</h3><button type="button" class="btn btn-sm btn-secondary" data-action="go-tab" data-tab="notifications">تعديل التبويبات</button></div><div class="toggle-grid">' + tabsSummaryHtml + '</div></div>' +
      '<div class="split-grid">' +
      '<div class="card"><div class="card-header"><h3 class="card-title">أحدث الأعطال المفتوحة</h3><button type="button" class="btn btn-sm btn-secondary" data-action="go-tab" data-tab="errors">فتح المركز</button></div><div class="items-list">' + errorsHtml + '</div></div>' +
      '<div class="card"><div class="card-header"><h3 class="card-title">أحدث خواطر الخير المعلقة</h3><button type="button" class="btn btn-sm btn-secondary" data-action="go-tab" data-tab="community">مراجعة الخواطر</button></div><div class="items-list">' + pendingHtml + '</div></div>' +
      '</div>';
  }

  function buildAiErrorReport(err) {
    const versions = Array.isArray(err.affected_versions) ? err.affected_versions.join(', ') : '';
    const models = Array.isArray(err.affected_models) ? err.affected_models.join(', ') : '';
    return [
      '[BUG_REPORT_ID: ' + (err.short_id || err.id || '') + ']',
      'Fingerprint: ' + (err.fingerprint || ''),
      'Layer: ' + (err.layer || '') + ' | Severity: ' + (err.severity || ''),
      'Source: ' + (err.source || '') + ' | Type: ' + (err.error_type || ''),
      'Affected Users: ' + (err.affected_devices_count || 1) + ' | Occurrences: ' + (err.occurrences_count || 1),
      'Latest Version: ' + (err.latest_app_version || '') + (versions ? ' | All Versions: ' + versions : ''),
      'Latest Device: ' + (err.latest_device_model || '') + (err.latest_os_version ? ' (' + err.latest_os_version + ')' : ''),
      models ? 'Models: ' + models : '',
      'Route: ' + (err.latest_route || '/'),
      'Message: ' + (err.sample_message || ''),
      'StackTrace:\n' + (err.sample_stack || '(لا يوجد StackTrace)'),
    ]
      .filter(Boolean)
      .join('\n');
  }

  function renderErrors() {
    const statuses = [
      { id: 'open', label: 'مفتوحة' },
      { id: 'resolved', label: 'تم الحل' },
      { id: 'ignored', label: 'مُتجاهلة' },
      { id: 'all', label: 'الكل' },
    ];
    const severities = [
      { id: 'all', label: 'كل الدرجات' },
      { id: 'fatal', label: 'خطير (Fatal)' },
      { id: 'error', label: 'خطأ (Error)' },
      { id: 'warning', label: 'تحذير (Warning)' },
    ];

    const listHtml =
      state.errors.items.length === 0
        ? '<div class="empty-state">لا توجد أعطال مطابقة لهذه التصفية.</div>'
        : state.errors.items
            .map(function (err) {
              const sevClass =
                err.severity === 'fatal'
                  ? 'badge-fatal'
                  : err.severity === 'warning'
                    ? 'badge-warning'
                    : 'badge-open';
              const statusClass =
                err.status === 'resolved'
                  ? 'badge-resolved'
                  : err.status === 'ignored'
                    ? 'badge-ignored'
                    : 'badge-pending';
              const statusText =
                err.status === 'resolved' ? 'تم الحل' : err.status === 'ignored' ? 'مُتجاهل' : 'مفتوح';

              return (
                '<div class="item-card">' +
                '<div class="item-head">' +
                '<div>' +
                '<h4 class="item-title">' + escapeHtml(err.title || err.error_type) + '</h4>' +
                '<div class="meta-row">' +
                '<span>المصدر: <code>' + escapeHtml(err.source) + '</code></span>' +
                '<span>الإصدار: <code>' + escapeHtml(err.latest_app_version || '—') + '</code></span>' +
                '<span>المسار: <code>' + escapeHtml(err.latest_route || '/') + '</code></span>' +
                '<span>الأجهزة: <strong>' + formatNumber(err.affected_devices_count) + '</strong></span>' +
                '<span>المرات: <strong>' + formatNumber(err.occurrences_count) + '</strong></span>' +
                '<span>آخر ظهور: ' + escapeHtml(formatDateCairo(err.last_seen_at)) + '</span>' +
                '</div></div>' +
                '<div class="actions-row">' +
                '<span class="badge ' + sevClass + '">' + escapeHtml(err.severity) + '</span>' +
                '<span class="badge ' + statusClass + '">' + statusText + '</span>' +
                '</div></div>' +
                '<div class="pre-box">' + escapeHtml(err.sample_message || 'بدون رسالة') + '</div>' +
                '<div class="actions-row">' +
                '<button type="button" class="btn btn-sm btn-gold" data-action="error-copy" data-id="' + escapeHtml(err.id) + '">نسخ التقرير للذكاء الاصطناعي</button>' +
                '<button type="button" class="btn btn-sm btn-secondary" data-action="error-detail" data-id="' + escapeHtml(err.id) + '">عرض التفاصيل والـ Stack</button>' +
                (err.status !== 'resolved'
                  ? '<button type="button" class="btn btn-sm btn-primary" data-action="error-status" data-id="' + escapeHtml(err.id) + '" data-status="resolved">تحديد كمحلول</button>'
                  : '') +
                (err.status !== 'ignored'
                  ? '<button type="button" class="btn btn-sm btn-warning" data-action="error-status" data-id="' + escapeHtml(err.id) + '" data-status="ignored">تجاهل</button>'
                  : '') +
                (err.status !== 'open'
                  ? '<button type="button" class="btn btn-sm btn-secondary" data-action="error-status" data-id="' + escapeHtml(err.id) + '" data-status="open">إعادة فتح</button>'
                  : '') +
                '</div></div>'
              );
            })
            .join('');

    el.mainContent.innerHTML =
      '<div class="toolbar">' +
      '<div class="filter-pills">' +
      statuses
        .map(function (st) {
          return (
            '<button type="button" class="pill-btn ' + (state.errors.status === st.id ? 'active' : '') + '" data-action="errors-filter-status" data-value="' + st.id + '">' + st.label + '</button>'
          );
        })
        .join('') +
      '</div>' +
      '<div class="filter-pills">' +
      severities
        .map(function (sv) {
          return (
            '<button type="button" class="pill-btn ' + (state.errors.severity === sv.id ? 'active' : '') + '" data-action="errors-filter-severity" data-value="' + sv.id + '">' + sv.label + '</button>'
          );
        })
        .join('') +
      '</div>' +
      '<form class="search-group" data-search-form="errors">' +
      '<input type="text" class="input" placeholder="بحث بالمصدر أو الرسالة..." value="' + escapeHtml(state.errors.search) + '">' +
      '<button type="submit" class="btn btn-secondary">بحث</button>' +
      '</form></div>' +
      '<p class="muted">إجمالي النتائج: ' + formatNumber(state.errors.total) + '</p>' +
      '<div class="items-list">' + listHtml + '</div>';
  }

  function renderGardens() {
    const filters = [
      { id: 'all_time', label: 'السبّاقون دائماً' },
      { id: 'weekly', label: 'فرسان الأسبوع' },
      { id: 'palaces', label: 'بناة القصور' },
      { id: 'shadow', label: 'المخفيون تمويهياً' },
      { id: 'hidden', label: 'المخفيون كلياً' },
      { id: 'banned', label: 'المحظورون' },
    ];

    const listHtml =
      state.gardens.items.length === 0
        ? '<div class="empty-state">لا توجد بساتين مطابقة.</div>'
        : state.gardens.items
            .map(function (g) {
              const isBanned =
                g.is_permanently_banned === true ||
                (g.spam_ban_until && Date.parse(g.spam_ban_until) > Date.now());
              const elementsHtml = GARDEN_ELEMENTS.map(function (elem) {
                return (
                  '<div class="element-box">' +
                  '<div class="element-top"><span>' + elem.label + '</span><strong>' + formatNumber(g[elem.col]) + '</strong></div>' +
                  '<div class="element-btns">' +
                  '<button type="button" class="btn btn-xs btn-secondary" data-action="garden-adjust" data-id="' + escapeHtml(g.user_id) + '" data-element="' + elem.key + '" data-delta="1">+1</button>' +
                  '<button type="button" class="btn btn-xs btn-secondary" data-action="garden-adjust" data-id="' + escapeHtml(g.user_id) + '" data-element="' + elem.key + '" data-delta="10">+10</button>' +
                  '<button type="button" class="btn btn-xs btn-danger" data-action="garden-adjust" data-id="' + escapeHtml(g.user_id) + '" data-element="' + elem.key + '" data-delta="-1">-1</button>' +
                  '<button type="button" class="btn btn-xs btn-danger" data-action="garden-adjust" data-id="' + escapeHtml(g.user_id) + '" data-element="' + elem.key + '" data-delta="-10">-10</button>' +
                  '</div></div>'
                );
              }).join('');

              return (
                '<div class="item-card">' +
                '<div class="item-head">' +
                '<div>' +
                '<h4 class="item-title">' + escapeHtml(g.display_name || 'ذاكر لله') + '</h4>' +
                '<div class="meta-row">' +
                (g.email ? '<span>البريد: <code>' + escapeHtml(g.email) + '</code></span>' : '') +
                '<span>المجموع الكلي: <strong>' + formatNumber(g.total_score) + '</strong></span>' +
                '<span>نقاط الأسبوع: <strong>' + formatNumber(g.effective_weekly_points) + '</strong></span>' +
                '<span>ID: <code>' + escapeHtml(g.user_id) + '</code></span>' +
                '</div></div>' +
                '<div class="actions-row">' +
                (g.is_shadow_hidden_by_admin ? '<span class="badge badge-shadow">مخفي عن الآخرين</span>' : '') +
                (g.is_hidden_by_admin ? '<span class="badge badge-muted">مخفي كلياً</span>' : '') +
                (isBanned ? '<span class="badge badge-banned">' + (g.is_permanently_banned ? 'حظر دائم' : 'حظر مؤقت') + '</span>' : '') +
                '</div></div>' +
                '<div class="garden-stats-grid">' + elementsHtml + '</div>' +
                '<div class="actions-row">' +
                '<button type="button" class="btn btn-sm btn-warning" data-action="garden-sub" data-sub="toggle_shadow_hide" data-id="' + escapeHtml(g.user_id) + '">' +
                (g.is_shadow_hidden_by_admin ? 'إلغاء الإخفاء التمويهي' : 'إخفاء عن البقية فقط (شبح)') +
                '</button>' +
                '<button type="button" class="btn btn-sm btn-secondary" data-action="garden-sub" data-sub="toggle_hide" data-id="' + escapeHtml(g.user_id) + '">' +
                (g.is_hidden_by_admin ? 'إظهار في البستان العام' : 'إخفاء كلي من العام') +
                '</button>' +
                (isBanned
                  ? '<button type="button" class="btn btn-sm btn-primary" data-action="garden-sub" data-sub="unban" data-id="' + escapeHtml(g.user_id) + '">فك الحظر فوراً</button>'
                  : '<button type="button" class="btn btn-sm btn-danger" data-action="garden-ban" data-id="' + escapeHtml(g.user_id) + '">حظر دائم</button>') +
                '</div></div>'
              );
            })
            .join('');

    el.mainContent.innerHTML =
      '<div class="toolbar">' +
      '<div class="filter-pills">' +
      filters
        .map(function (f) {
          return (
            '<button type="button" class="pill-btn ' + (state.gardens.filter === f.id ? 'active' : '') + '" data-action="gardens-filter" data-value="' + f.id + '">' + f.label + '</button>'
          );
        })
        .join('') +
      '</div>' +
      '<form class="search-group" data-search-form="gardens">' +
      '<input type="text" class="input" placeholder="ابحث بالاسم أو الجيميل أو UUID..." value="' + escapeHtml(state.gardens.search) + '">' +
      '<button type="submit" class="btn btn-secondary">بحث</button>' +
      '</form></div>' +
      '<p class="muted">إجمالي البساتين في العرض: ' + formatNumber(state.gardens.total) + '</p>' +
      '<div class="items-list">' + listHtml + '</div>';
  }

  function renderCommunity() {
    const c = state.community.counts || { pending: 0, reported: 0 };
    const filters = [
      { id: 'pending', label: 'قيد المراجعة (' + formatNumber(c.pending) + ')' },
      { id: 'reported', label: 'بلاغات (' + formatNumber(c.reported) + ')' },
      { id: 'approved', label: 'المنشورة' },
      { id: 'rejected', label: 'المرفوضة' },
    ];

    const listHtml =
      state.community.items.length === 0
        ? '<div class="empty-state">لا توجد منشورات في هذا القسم حالياً.</div>'
        : state.community.items
            .map(function (p) {
              const catLabel =
                p.category === 'dua' ? 'دعاء' : p.category === 'ayah' ? 'تدبر آية' : 'خاطرة';
              const reportsHtml = Array.isArray(p.reports) && p.reports.length > 0
                ? '<div class="alert alert-error"><strong>أسباب البلاغات (' + p.reports.length + '):</strong> ' +
                  p.reports
                    .map(function (r) {
                      return escapeHtml(r.reason || 'بدون سبب');
                    })
                    .join(' • ') +
                  '</div>'
                : '';

              return (
                '<div class="item-card">' +
                '<div class="item-head">' +
                '<div>' +
                '<h4 class="item-title">' + escapeHtml(p.author_name || 'مستخدم') + '</h4>' +
                '<div class="meta-row">' +
                '<span>التصنيف: ' + catLabel + '</span>' +
                '<span>الإعجابات: ' + formatNumber(p.likes_count) + '</span>' +
                '<span>التاريخ: ' + escapeHtml(formatDateCairo(p.created_at)) + '</span>' +
                '</div></div>' +
                '<span class="badge badge-' + escapeHtml(p.status) + '">' + escapeHtml(p.status) + '</span>' +
                '</div>' +
                reportsHtml +
                '<div class="post-content">' + escapeHtml(p.content) + '</div>' +
                (p.rejection_reason
                  ? '<p class="muted">سبب الرفض: ' + escapeHtml(p.rejection_reason) + '</p>'
                  : '') +
                '<div class="actions-row">' +
                (p.status !== 'approved'
                  ? '<button type="button" class="btn btn-sm btn-primary" data-action="community-sub" data-sub="approve" data-id="' + escapeHtml(p.id) + '">موافقة ونشر</button>'
                  : '') +
                (p.status !== 'rejected'
                  ? '<button type="button" class="btn btn-sm btn-warning" data-action="community-reject" data-id="' + escapeHtml(p.id) + '">رفض</button>'
                  : '') +
                (Array.isArray(p.reports) && p.reports.length > 0
                  ? '<button type="button" class="btn btn-sm btn-secondary" data-action="community-sub" data-sub="dismiss_reports" data-id="' + escapeHtml(p.id) + '">تجاهل البلاغات</button>'
                  : '') +
                '<button type="button" class="btn btn-sm btn-danger" data-action="community-sub" data-sub="delete" data-id="' + escapeHtml(p.id) + '">حذف نهائي</button>' +
                '</div></div>'
              );
            })
            .join('');

    el.mainContent.innerHTML =
      '<div class="toolbar">' +
      '<div class="filter-pills">' +
      filters
        .map(function (f) {
          return (
            '<button type="button" class="pill-btn ' + (state.community.filter === f.id ? 'active' : '') + '" data-action="community-filter" data-value="' + f.id + '">' + f.label + '</button>'
          );
        })
        .join('') +
      '</div>' +
      '<form class="search-group" data-search-form="community">' +
      '<input type="text" class="input" placeholder="ابحث باسم الكاتب أو النص..." value="' + escapeHtml(state.community.search) + '">' +
      '<button type="submit" class="btn btn-secondary">بحث</button>' +
      '</form></div>' +
      '<div class="items-list">' + listHtml + '</div>';
  }

  function renderNotifications() {
    const tabs = state.notifications.tabs || {};
    const togglesHtml = TAB_OPTIONS.map(function (t) {
      const checked = tabs[t.key] !== false ? 'checked' : '';
      return (
        '<div class="toggle-tile">' +
        '<div><strong>' + escapeHtml(t.label) + '</strong><p class="muted">' +
        (tabs[t.key] !== false ? 'ظاهر في التطبيق' : 'مخفي عن المستخدمين') +
        '</p></div>' +
        '<label class="switch">' +
        '<input type="checkbox" data-action="toggle-tab" data-column="' + t.key + '" ' + checked + '>' +
        '<span class="slider"></span>' +
        '</label></div>'
      );
    }).join('');

    const routeOptionsHtml = Object.keys(ROUTE_LABELS)
      .map(function (k) {
        return '<option value="' + escapeHtml(k) + '">' + escapeHtml(ROUTE_LABELS[k]) + '</option>';
      })
      .join('');

    const itemsHtml =
      state.notifications.items.length === 0
        ? '<div class="empty-state">لا توجد إشعارات مسجلة بعد.</div>'
        : state.notifications.items
            .map(function (n) {
              const active = n.is_active === true;
              const routeText = n.action_target ? ROUTE_LABELS[n.action_target] || n.action_target : 'إشعار عام';
              return (
                '<div class="item-card">' +
                '<div class="item-head">' +
                '<div>' +
                '<h4 class="item-title">' + escapeHtml(n.title) + '</h4>' +
                '<div class="meta-row">' +
                '<span>الوجهة: ' + escapeHtml(routeText) + '</span>' +
                '<span>النقرات: <strong>' + formatNumber(n.clicks_count) + '</strong></span>' +
                '<span>الإتمام: <strong>' + formatNumber(n.completions_count) + '</strong></span>' +
                '<span>' + (n.target_user_id ? 'خاص لمستخدم' : 'عام للجميع') + '</span>' +
                '<span>' + escapeHtml(formatDateCairo(n.created_at)) + '</span>' +
                '</div></div>' +
                '<div class="actions-row">' +
                '<span class="badge ' + (active ? 'badge-active' : 'badge-muted') + '">' + (active ? 'ظاهر' : 'مخفي') + '</span>' +
                '<button type="button" class="btn btn-sm ' + (active ? 'btn-danger' : 'btn-primary') + '" data-action="toggle-notif" data-id="' + escapeHtml(n.id) + '" data-active="' + (active ? '0' : '1') + '">' +
                (active ? 'إخفاء الإشعار' : 'إعادة إظهار') +
                '</button>' +
                '</div></div>' +
                '<p class="muted">' + escapeHtml(n.body) + '</p>' +
                '</div>'
              );
            })
            .join('');

    el.mainContent.innerHTML =
      '<div class="card"><div class="card-header"><h3 class="card-title">إدارة تبويبات الشريط السفلي (لحظياً)</h3></div><div class="toggle-grid">' + togglesHtml + '</div></div>' +
      '<div class="card"><div class="card-header"><h3 class="card-title">إرسال إشعار جديد للتطبيق</h3></div>' +
      '<form id="create-notif-form" class="form-grid">' +
      '<div><label class="field-label" for="notif-title">عنوان الإشعار</label><input id="notif-title" type="text" class="input" maxlength="120" required placeholder="مثال: سنن يوم الجمعة المبارك"></div>' +
      '<div><label class="field-label" for="notif-route">الوجهة عند الضغط</label><select id="notif-route" class="select">' + routeOptionsHtml + '</select></div>' +
      '<div class="form-span-full"><label class="field-label" for="notif-body">نص الرسالة</label><textarea id="notif-body" class="textarea" maxlength="1200" required placeholder="اكتب محتوى الإشعار هنا..."></textarea></div>' +
      '<div><label class="field-label" for="notif-target">UUID مستخدم محدد (اختياري)</label><input id="notif-target" type="text" class="input mono" placeholder="اتركه فارغاً للإرسال لجميع المستخدمين"></div>' +
      '<div style="display:flex;align-items:flex-end;"><button type="submit" class="btn btn-gold btn-full">نشر الإشعار الآن</button></div>' +
      '</form></div>' +
      '<div class="card"><div class="card-header"><h3 class="card-title">سجل الإشعارات (' + formatNumber(state.notifications.total) + ')</h3></div><div class="items-list">' + itemsHtml + '</div></div>';
  }

  function renderCircles() {
    const views = [
      { id: 'circles', label: 'الحلقات الجماعية' },
      { id: 'bans', label: 'سجل حظر الحلقات' },
    ];

    let listHtml = '';
    if (state.circles.items.length === 0) {
      listHtml = '<div class="empty-state">لا توجد سجلات مطابقة في هذا القسم.</div>';
    } else if (state.circles.view === 'bans') {
      listHtml = state.circles.items
        .map(function (b) {
          const activeBan =
            b.is_permanently_banned === true ||
            (b.spam_ban_until && Date.parse(b.spam_ban_until) > Date.now());
          return (
            '<div class="item-card">' +
            '<div class="item-head">' +
            '<div>' +
            '<h4 class="item-title">' + escapeHtml(b.display_name || 'مشارك في الحلقات') + '</h4>' +
            '<div class="meta-row">' +
            (b.email ? '<span>البريد: <code>' + escapeHtml(b.email) + '</code></span>' : '') +
            '<span>الجهاز: <code>' + escapeHtml(b.device_id) + '</code></span>' +
            '<span>مجموع التسبيح: <strong>' + formatNumber(b.total_contributed) + '</strong></span>' +
            '<span>المرحلة: ' + escapeHtml(b.spam_ban_stage) + '/4</span>' +
            '</div></div>' +
            '<span class="badge ' + (activeBan ? 'badge-banned' : 'badge-resolved') + '">' +
            (b.is_permanently_banned ? 'حظر دائم' : activeBan ? 'حظر مؤقت' : 'سليم / منتهي') +
            '</span></div>' +
            (b.last_ban_reason ? '<p class="muted">السبب: ' + escapeHtml(b.last_ban_reason) + '</p>' : '') +
            '<div class="actions-row">' +
            (activeBan
              ? '<button type="button" class="btn btn-sm btn-primary" data-action="circle-ban-sub" data-sub="unban_participant" data-device="' + escapeHtml(b.device_id) + '">فك الحظر</button>'
              : '<button type="button" class="btn btn-sm btn-danger" data-action="circle-ban-perm" data-device="' + escapeHtml(b.device_id) + '">حظر دائم</button>') +
            '</div></div>'
          );
        })
        .join('');
    } else {
      listHtml = state.circles.items
        .map(function (c) {
          const target = Math.max(1, Number(c.target_count || 1));
          const cur = Math.max(0, Number(c.current_count || 0));
          const pct = Math.min(100, Math.round((cur / target) * 100));
          return (
            '<div class="item-card">' +
            '<div class="item-head">' +
            '<div>' +
            '<h4 class="item-title">' + escapeHtml(c.title) + ' <code class="badge badge-info">' + escapeHtml(c.share_code) + '</code></h4>' +
            '<div class="meta-row">' +
            '<span>الذكر: ' + escapeHtml(c.dhikr_phrase) + '</span>' +
            '<span>المنشئ: ' + escapeHtml(c.creator_name) + '</span>' +
            '<span>المشاركون: <strong>' + formatNumber(c.participants_count) + '</strong></span>' +
            '<span>التقدم: <strong>' + formatNumber(cur) + ' / ' + formatNumber(target) + ' (' + pct + '%)</strong></span>' +
            '</div></div>' +
            '<span class="badge ' + (c.is_active ? 'badge-active' : 'badge-muted') + '">' +
            (c.is_active ? 'نشطة' : 'متوقفة') +
            '</span></div>' +
            '<div class="progress-bar"><div class="progress-fill" style="width:' + pct + '%"></div></div>' +
            '<div class="actions-row">' +
            '<button type="button" class="btn btn-sm ' + (c.is_active ? 'btn-warning' : 'btn-primary') + '" data-action="circle-toggle" data-id="' + escapeHtml(c.id) + '" data-active="' + (c.is_active ? '0' : '1') + '">' +
            (c.is_active ? 'إيقاف الحلقة' : 'تفعيل الحلقة') +
            '</button>' +
            '<button type="button" class="btn btn-sm btn-danger" data-action="circle-delete" data-id="' + escapeHtml(c.id) + '">حذف الحلقة</button>' +
            '</div></div>'
          );
        })
        .join('');
    }

    el.mainContent.innerHTML =
      '<div class="toolbar">' +
      '<div class="filter-pills">' +
      views
        .map(function (v) {
          return (
            '<button type="button" class="pill-btn ' + (state.circles.view === v.id ? 'active' : '') + '" data-action="circles-view" data-value="' + v.id + '">' + v.label + '</button>'
          );
        })
        .join('') +
      '</div>' +
      '<form class="search-group" data-search-form="circles">' +
      '<input type="text" class="input" placeholder="ابحث باسم الحلقة أو الكود أو الجهاز..." value="' + escapeHtml(state.circles.search) + '">' +
      '<button type="submit" class="btn btn-secondary">بحث</button>' +
      '</form></div>' +
      '<p class="muted">إجمالي السجلات: ' + formatNumber(state.circles.total) + '</p>' +
      '<div class="items-list">' + listHtml + '</div>';
  }

  function openModal(title, bodyHtml, footerHtml) {
    el.modalTitle.textContent = title;
    el.modalBody.innerHTML = bodyHtml;
    el.modalFooter.innerHTML = footerHtml || '';
    el.modalOverlay.classList.remove('hidden');
  }

  function closeModal() {
    el.modalOverlay.classList.add('hidden');
    el.modalBody.innerHTML = '';
    el.modalFooter.innerHTML = '';
  }

  async function openErrorDetailModal(groupId) {
    openModal('تفاصيل العطل', '<div class="empty-state">جاري تحميل التفاصيل...</div>', '');
    try {
      const data = await apiCall('error_detail', { groupId: groupId });
      const g = data.group;
      const reportText = buildAiErrorReport(g);
      const devicesHtml = (data.devices || [])
        .map(function (d) {
          return (
            '<li><code>' +
            escapeHtml(d.device_model) +
            '</code> • ' +
            escapeHtml(d.os_version) +
            ' • v' +
            escapeHtml(d.app_version) +
            ' (' +
            formatNumber(d.occurrences_count) +
            ' مرة)</li>'
          );
        })
        .join('');

      openModal(
        g.title || 'تفاصيل العطل',
        '<div><strong>التقرير الجاهز للنسخ:</strong><pre class="pre-box">' +
          escapeHtml(reportText) +
          '</pre></div>' +
          (devicesHtml ? '<div><strong>أحدث الأجهزة المتأثرة:</strong><ul>' + devicesHtml + '</ul></div>' : ''),
        '<button type="button" class="btn btn-gold" id="modal-copy-report-btn">نسخ التقرير الكامل</button>' +
          '<button type="button" class="btn btn-secondary" id="modal-dismiss-btn">إغلاق</button>',
      );

      document.getElementById('modal-copy-report-btn').addEventListener('click', function () {
        copyText(reportText, 'تم نسخ تقرير الخطأ للمساعد الذكي.');
      });
      document.getElementById('modal-dismiss-btn').addEventListener('click', closeModal);
    } catch (err) {
      closeModal();
      showToast(err.message, true);
    }
  }

  el.requestOtpBtn.addEventListener('click', async function () {
    hideLoginAlert();
    el.requestOtpBtn.disabled = true;
    try {
      const data = await apiCall('request_otp');
      showLoginAlert(data.message || 'تم إرسال الرمز عبر تليجرام.', true);
      state.otpCooldownUntil = Date.now() + 60000;
      updateOtpButtonCooldown();
      el.otpInput.focus();
    } catch (err) {
      el.requestOtpBtn.disabled = false;
      showLoginAlert(err.message, false);
    }
  });

  el.otpForm.addEventListener('submit', async function (e) {
    e.preventDefault();
    hideLoginAlert();
    const code = el.otpInput.value.replace(/\D/g, '').trim();
    if (code.length !== 6) {
      showLoginAlert('أدخل رمزاً مكوّناً من 6 أرقام.', false);
      return;
    }
    el.verifyOtpBtn.disabled = true;
    try {
      const data = await apiCall('verify_otp', { code: code });
      saveSession(data.token, data.expiresAt);
      el.otpInput.value = '';
      renderAuthSwitch();
      setActiveTab('overview');
    } catch (err) {
      showLoginAlert(err.message, false);
    } finally {
      el.verifyOtpBtn.disabled = false;
    }
  });

  el.logoutBtn.addEventListener('click', async function () {
    try {
      await apiCall('logout');
    } catch (_) {}
    clearSession();
    renderAuthSwitch();
    showToast('تم تسجيل الخروج بنجاح.');
  });

  el.refreshBtn.addEventListener('click', loadActiveTab);
  el.openSidebarBtn.addEventListener('click', openMobileSidebar);
  el.closeSidebarBtn.addEventListener('click', closeMobileSidebar);
  el.sidebarBackdrop.addEventListener('click', closeMobileSidebar);
  el.modalCloseBtn.addEventListener('click', closeModal);
  el.modalOverlay.addEventListener('click', function (e) {
    if (e.target === el.modalOverlay) closeModal();
  });

  document.querySelectorAll('.nav-item[data-tab]').forEach(function (btn) {
    btn.addEventListener('click', function () {
      setActiveTab(btn.getAttribute('data-tab'));
    });
  });

  el.mainContent.addEventListener('submit', async function (e) {
    const searchForm = e.target.closest('form[data-search-form]');
    if (searchForm) {
      e.preventDefault();
      const targetTab = searchForm.getAttribute('data-search-form');
      const val = (searchForm.querySelector('input') || {}).value || '';
      state[targetTab].search = val.trim();
      loadActiveTab();
      return;
    }

    if (e.target.id === 'create-notif-form') {
      e.preventDefault();
      const title = document.getElementById('notif-title').value.trim();
      const bodyText = document.getElementById('notif-body').value.trim();
      const route = document.getElementById('notif-route').value;
      const targetUserId = document.getElementById('notif-target').value.trim();
      const routeLabel = ROUTE_LABELS[route] || '';
      try {
        await apiCall('create_notification', {
          title: title,
          body: bodyText,
          route: route,
          routeLabel: routeLabel,
          targetUserId: targetUserId,
        });
        showToast('تم نشر الإشعار بنجاح.');
        loadActiveTab();
      } catch (err) {
        showToast(err.message, true);
      }
    }
  });

  el.mainContent.addEventListener('change', async function (e) {
    const toggle = e.target.closest('input[data-action="toggle-tab"]');
    if (!toggle) return;
    const col = toggle.getAttribute('data-column');
    const visible = toggle.checked;
    try {
      await apiCall('toggle_tab', { column: col, visible: visible });
      showToast('تم تحديث التبويب في التطبيق فوراً.');
      loadActiveTab();
    } catch (err) {
      toggle.checked = !visible;
      showToast(err.message, true);
    }
  });

  el.mainContent.addEventListener('click', async function (e) {
    const btn = e.target.closest('[data-action]');
    if (!btn) return;
    const action = btn.getAttribute('data-action');

    if (action === 'go-tab') {
      setActiveTab(btn.getAttribute('data-tab'));
      return;
    }

    if (action === 'errors-filter-status') {
      state.errors.status = btn.getAttribute('data-value');
      loadActiveTab();
      return;
    }

    if (action === 'errors-filter-severity') {
      state.errors.severity = btn.getAttribute('data-value');
      loadActiveTab();
      return;
    }

    if (action === 'error-copy') {
      const id = btn.getAttribute('data-id');
      const errObj = state.errors.items.find(function (x) {
        return x.id === id;
      });
      if (errObj) copyText(buildAiErrorReport(errObj), 'تم نسخ التقرير للمساعد الذكي.');
      return;
    }

    if (action === 'error-detail') {
      openErrorDetailModal(btn.getAttribute('data-id'));
      return;
    }

    if (action === 'error-status') {
      btn.disabled = true;
      try {
        await apiCall('update_error_status', {
          groupId: btn.getAttribute('data-id'),
          status: btn.getAttribute('data-status'),
        });
        showToast('تم تحديث حالة الخطأ.');
        loadActiveTab();
      } catch (err) {
        showToast(err.message, true);
        btn.disabled = false;
      }
      return;
    }

    if (action === 'gardens-filter') {
      state.gardens.filter = btn.getAttribute('data-value');
      loadActiveTab();
      return;
    }

    if (action === 'garden-adjust') {
      btn.disabled = true;
      try {
        await apiCall('garden_action', {
          userId: btn.getAttribute('data-id'),
          subAction: 'adjust_element',
          element: btn.getAttribute('data-element'),
          delta: Number(btn.getAttribute('data-delta')),
        });
        showToast('تم تحديث رصيد البستان ومزامنة الروضات.');
        loadActiveTab();
      } catch (err) {
        showToast(err.message, true);
        btn.disabled = false;
      }
      return;
    }

    if (action === 'garden-sub') {
      btn.disabled = true;
      try {
        await apiCall('garden_action', {
          userId: btn.getAttribute('data-id'),
          subAction: btn.getAttribute('data-sub'),
        });
        showToast('تم تنفيذ الإجراء على البستان.');
        loadActiveTab();
      } catch (err) {
        showToast(err.message, true);
        btn.disabled = false;
      }
      return;
    }

    if (action === 'garden-ban') {
      const reason = window.prompt('سبب الحظر الدائم (اختياري):', '') || '';
      btn.disabled = true;
      try {
        await apiCall('garden_action', {
          userId: btn.getAttribute('data-id'),
          subAction: 'ban_perm',
          reason: reason,
        });
        showToast('تم الحظر الدائم للمستخدم.');
        loadActiveTab();
      } catch (err) {
        showToast(err.message, true);
        btn.disabled = false;
      }
      return;
    }

    if (action === 'community-filter') {
      state.community.filter = btn.getAttribute('data-value');
      loadActiveTab();
      return;
    }

    if (action === 'community-sub') {
      const sub = btn.getAttribute('data-sub');
      if (sub === 'delete' && !window.confirm('هل أنت متأكد من حذف هذا المنشور؟')) return;
      btn.disabled = true;
      try {
        await apiCall('community_action', {
          postId: btn.getAttribute('data-id'),
          subAction: sub,
        });
        showToast('تم تحديث حالة المنشور.');
        loadActiveTab();
      } catch (err) {
        showToast(err.message, true);
        btn.disabled = false;
      }
      return;
    }

    if (action === 'community-reject') {
      const reason = window.prompt('سبب الرفض (اختياري):', '') || '';
      btn.disabled = true;
      try {
        await apiCall('community_action', {
          postId: btn.getAttribute('data-id'),
          subAction: 'reject',
          reason: reason,
        });
        showToast('تم رفض المنشور.');
        loadActiveTab();
      } catch (err) {
        showToast(err.message, true);
        btn.disabled = false;
      }
      return;
    }

    if (action === 'toggle-notif') {
      btn.disabled = true;
      try {
        await apiCall('toggle_notification', {
          notificationId: btn.getAttribute('data-id'),
          isActive: btn.getAttribute('data-active') === '1',
        });
        showToast('تم تحديث حالة الإشعار.');
        loadActiveTab();
      } catch (err) {
        showToast(err.message, true);
        btn.disabled = false;
      }
      return;
    }

    if (action === 'circles-view') {
      state.circles.view = btn.getAttribute('data-value');
      loadActiveTab();
      return;
    }

    if (action === 'circle-toggle') {
      btn.disabled = true;
      try {
        await apiCall('circle_action', {
          subAction: 'toggle_circle_active',
          circleId: btn.getAttribute('data-id'),
          isActive: btn.getAttribute('data-active') === '1',
        });
        showToast('تم تحديث حالة الحلقة.');
        loadActiveTab();
      } catch (err) {
        showToast(err.message, true);
        btn.disabled = false;
      }
      return;
    }

    if (action === 'circle-delete') {
      if (!window.confirm('هل تريد حذف هذه الحلقة نهائياً؟')) return;
      btn.disabled = true;
      try {
        await apiCall('circle_action', {
          subAction: 'delete_circle',
          circleId: btn.getAttribute('data-id'),
        });
        showToast('تم حذف الحلقة.');
        loadActiveTab();
      } catch (err) {
        showToast(err.message, true);
        btn.disabled = false;
      }
      return;
    }

    if (action === 'circle-ban-sub') {
      btn.disabled = true;
      try {
        await apiCall('circle_action', {
          subAction: btn.getAttribute('data-sub'),
          deviceId: btn.getAttribute('data-device'),
        });
        showToast('تم تحديث حالة المشارك.');
        loadActiveTab();
      } catch (err) {
        showToast(err.message, true);
        btn.disabled = false;
      }
      return;
    }

    if (action === 'circle-ban-perm') {
      const reason = window.prompt('سبب الحظر الدائم (اختياري):', '') || '';
      btn.disabled = true;
      try {
        await apiCall('circle_action', {
          subAction: 'ban_perm_participant',
          deviceId: btn.getAttribute('data-device'),
          reason: reason,
        });
        showToast('تم حظر المشارك نهائياً.');
        loadActiveTab();
      } catch (err) {
        showToast(err.message, true);
        btn.disabled = false;
      }
    }
  });

  if (loadStoredSession()) {
    renderAuthSwitch();
    setActiveTab('overview');
  } else {
    renderAuthSwitch();
  }
})();
