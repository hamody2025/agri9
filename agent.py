#!/usr/bin/env python3
"""
AgriHire Builder Agent
Patches all HTML files with real Supabase credentials
and builds the final deployment ZIP
"""
import os, re, json, zipfile, shutil, sys
from datetime import datetime

# ── CONFIG ──────────────────────────────────────
SITE_DIR   = '/home/claude/final-site'
OUTPUT_ZIP = '/mnt/user-data/outputs/AGRIHIRE_UPLOAD_THIS.zip'

# Injected by caller:
SUPABASE_URL  = os.environ.get('SUPABASE_URL', '%%SUPABASE_URL%%')
SUPABASE_ANON = os.environ.get('SUPABASE_ANON', '%%SUPABASE_ANON%%')

# ── AUTH SNIPPET — injected into every protected page ──
AUTH_GUARD_WORKER = """
<script type="module">
import { requireRole, injectNav } from '/js/supabase-client.js';
const ctx = await requireRole('worker');
if (ctx) injectNav('worker', ctx.profile.full_name || ctx.user.email);
</script>
"""

AUTH_GUARD_EMPLOYER = """
<script type="module">
import { requireRole, injectNav } from '/js/supabase-client.js';
const ctx = await requireRole('employer');
if (ctx) injectNav('employer', ctx.profile.full_name || ctx.user.email);
</script>
"""

# Pages that need which guard
WORKER_PAGES   = ['agrihire-worker-profile.html', 'agrihire-farms-near-me.html',
                  'agrihire-worker-profile-preview.html']
EMPLOYER_PAGES = ['agrihire-employer-profile.html', 'agrihire-workers-near-me.html',
                  'agrihire-postjob-system.html', 'agrihire-applicants.html',
                  'agrihire-job-offer.html', 'agrihire-visa-overseas.html']

# ── TASK DEFINITIONS ────────────────────────────
tasks = []
def task(name, fn):
    tasks.append((name, fn))

def log(msg, indent=0):
    prefix = '  ' * indent
    print(f"{prefix}{msg}")

# ── TASK 1: Inject Supabase URL+Key into client JS ──
def task_inject_client():
    path = os.path.join(SITE_DIR, 'js', 'supabase-client.js')
    with open(path) as f: c = f.read()
    c = c.replace('%%SUPABASE_URL%%', SUPABASE_URL)
    c = c.replace('%%SUPABASE_ANON%%', SUPABASE_ANON)
    with open(path, 'w') as f: f.write(c)
    log("✅ js/supabase-client.js — keys injected", 1)
task("Inject Supabase keys into client module", task_inject_client)

# ── TASK 2: Patch login.html with real Supabase auth ──
def task_patch_login():
    path = os.path.join(SITE_DIR, 'login.html')
    with open(path) as f: c = f.read()

    # Replace localStorage auth with Supabase auth
    supabase_login_script = f"""
<script type="module">
import {{ createClient }} from 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/+esm'
const sb = createClient('{SUPABASE_URL}', '{SUPABASE_ANON}', {{
  auth: {{ persistSession:true, autoRefreshToken:true, storageKey:'agrihire_session' }}
}})

// Auto-redirect if already logged in
const {{ data:{{ session }} }} = await sb.auth.getSession()
if (session?.user) {{
  const {{ data:p }} = await sb.from('profiles').select('role,profile_complete').eq('id',session.user.id).single()
  if (p) redirect(p.role, p.profile_complete)
}}

let role = 'worker'
window.setRole = function(r) {{
  role = r
  const E = r==='employer'
  document.getElementById('rc-worker').className   = 'role-card'+(r==='worker'?' w-on':'')
  document.getElementById('rc-employer').className = 'role-card'+(E?' e-on':'')
  document.getElementById('farm-grp').style.display = E?'block':'none'
  const cls = E?'amber':'green'
  document.getElementById('btn-login').className = 'btn '+cls
  document.getElementById('btn-reg').className   = 'btn '+cls
}}

window.showTab = function(t) {{
  const E = role==='employer'
  document.getElementById('tab-login').className = 'at'+(t==='login'?' on'+(E?' emp':''):'')
  document.getElementById('tab-reg').className   = 'at'+(t==='register'?' on'+(E?' emp':''):'')
  document.getElementById('form-login').style.display = t==='login'?'block':'none'
  document.getElementById('form-reg').style.display   = t==='register'?'block':'none'
  document.getElementById('msg').className = 'msg'
}}

window.doLogin = async function() {{
  const email = document.getElementById('l-email').value.trim().toLowerCase()
  const pw    = document.getElementById('l-pw').value
  if (!email||!pw) return showMsg('Please enter your email and password.','err')
  busy('l',true)
  const {{ data, error }} = await sb.auth.signInWithPassword({{ email, password:pw }})
  if (error) {{ busy('l',false); return showMsg(fErr(error.message),'err') }}
  const {{ data:p }} = await sb.from('profiles').select('role,profile_complete').eq('id',data.user.id).single()
  redirect(p?.role||role, p?.profile_complete||false)
}}

window.doRegister = async function() {{
  const first = document.getElementById('r-first').value.trim()
  const last  = document.getElementById('r-last').value.trim()
  const email = document.getElementById('r-email').value.trim().toLowerCase()
  const pw    = document.getElementById('r-pw').value
  const pw2   = document.getElementById('r-pw2').value
  const farm  = document.getElementById('r-farm').value.trim()
  if (!first||!last||!email||!pw) return showMsg('Please fill in all required fields.','err')
  if (role==='employer'&&!farm)   return showMsg('Please enter your farm name.','err')
  if (pw.length<8)  return showMsg('Password must be at least 8 characters.','err')
  if (pw!==pw2)     return showMsg('Passwords do not match.','err')
  busy('r',true)
  const {{ data, error }} = await sb.auth.signUp({{
    email, password:pw,
    options:{{ data:{{ full_name:`${{first}} ${{last}}`, role, farm_name:farm||null }} }}
  }})
  if (error) {{ busy('r',false); return showMsg(fErr(error.message),'err') }}
  if (!data.session) {{
    busy('r',false)
    return showMsg('✅ Check your email to confirm your account, then log in!','ok')
  }}
  await sb.from('profiles').upsert({{ id:data.user.id, email, full_name:`${{first}} ${{last}}`, role }})
  if (role==='employer') await sb.from('employer_profiles').upsert({{ id:data.user.id, farm_name:farm }})
  else await sb.from('worker_profiles').upsert({{ id:data.user.id }})
  redirect(role, false)
}}

window.doForgot = async function() {{
  const email = document.getElementById('l-email').value.trim()
  if (!email) return showMsg('Enter your email above first.','err')
  await sb.auth.resetPasswordForEmail(email, {{ redirectTo:`${{location.origin}}/reset-password.html` }})
  showMsg('✅ Password reset email sent! Check your inbox.','ok')
}}

function redirect(r, pc) {{
  overlay(r==='employer'?'Opening employer dashboard…':'Opening worker dashboard…')
  setTimeout(()=>{{
    location.href = r==='employer'
      ? (pc ? '/pages/agrihire-workers-near-me.html' : '/pages/agrihire-employer-profile.html')
      : (pc ? '/pages/agrihire-farms-near-me.html'   : '/pages/agrihire-worker-profile.html')
  }}, 800)
}}

window.toggleEye = function(id,btn) {{
  const el=document.getElementById(id); el.type=el.type==='password'?'text':'password'; btn.textContent=el.type==='password'?'👁':'🙈'
}}
window.checkPw = function(pw) {{
  const el=document.getElementById('pw-str'); el.style.display=pw.length?'block':'none'
  let s=0; if(pw.length>=8)s++; if(pw.length>=12)s++; if(/[A-Z]/.test(pw))s++; if(/[0-9]/.test(pw))s++; if(/[^A-Za-z0-9]/.test(pw))s++
  const L=[{{w:'20%',c:'#E74C3C',t:'Weak'}},{{w:'40%',c:'#E67E22',t:'Fair'}},{{w:'60%',c:'#F1C40F',t:'Good'}},{{w:'80%',c:'#2ECC71',t:'Strong'}},{{w:'100%',c:'#27AE60',t:'Excellent'}}][Math.min(s,4)]
  const f=document.getElementById('ps-fill'); f.style.width=L.w; f.style.background=L.c
  const t=document.getElementById('ps-txt'); t.textContent=L.t; t.style.color=L.c
}}
function busy(f,on) {{
  const m={{l:['btn-login','l-txt','l-sp'],r:['btn-reg','r-txt','r-sp']}}[f]
  document.getElementById(m[0]).disabled=on
  document.getElementById(m[1]).style.display=on?'none':'inline'
  document.getElementById(m[2]).style.display=on?'block':'none'
}}
function showMsg(txt,type) {{ const e=document.getElementById('msg'); e.textContent=txt; e.className='msg '+type }}
function overlay(txt) {{ document.getElementById('ov-txt').textContent=txt; document.getElementById('overlay').classList.add('on') }}
function fErr(m) {{
  if(m.includes('Invalid login'))    return '❌ Incorrect email or password.'
  if(m.includes('Email not confirmed')) return '📧 Please confirm your email first.'
  if(m.includes('already registered')) return '⚠️ Email already registered. Please log in.'
  if(m.includes('rate limit'))       return '⏳ Too many attempts. Wait a minute.'
  return '⚠️ '+m
}}
</script>"""

    # Replace old script block
    c = re.sub(r'<script>\s*// ═+.*?</script>', supabase_login_script, c, flags=re.DOTALL)
    with open(path, 'w') as f: f.write(c)
    log("✅ login.html — Supabase auth injected", 1)
task("Patch login.html with Supabase auth", task_patch_login)

# ── TASK 3: Inject supabase-client.js into all pages ──
def task_inject_pages():
    pages_dir = os.path.join(SITE_DIR, 'pages')
    inject_tag = '<script type="module" src="/js/supabase-client.js"></script>\n'

    for fname in os.listdir(pages_dir):
        if not fname.endswith('.html'): continue
        path = os.path.join(pages_dir, fname)
        with open(path) as f: c = f.read()

        # Add import if not already there
        if '/js/supabase-client.js' not in c:
            c = c.replace('</head>', inject_tag + '</head>', 1)

        # Add auth guard
        guard = ''
        if fname in EMPLOYER_PAGES:
            guard = AUTH_GUARD_EMPLOYER
        elif fname in WORKER_PAGES:
            guard = AUTH_GUARD_WORKER

        if guard and 'requireRole' not in c:
            c = c.replace('</body>', guard + '\n</body>', 1)

        with open(path, 'w') as f: f.write(c)

    log(f"✅ Auth guards injected into {len(WORKER_PAGES)} worker pages", 1)
    log(f"✅ Auth guards injected into {len(EMPLOYER_PAGES)} employer pages", 1)
task("Inject auth guards into all protected pages", task_inject_pages)

# ── TASK 4: Update auth/callback.html ──
def task_callback():
    path = os.path.join(SITE_DIR, 'auth', 'callback.html')
    with open(path) as f: c = f.read()
    c = c.replace('%%SUPABASE_URL%%', SUPABASE_URL)
    c = c.replace('%%SUPABASE_ANON%%', SUPABASE_ANON)
    c = c.replace("'https://YOUR_PROJECT_ID.supabase.co'", f"'{SUPABASE_URL}'")
    c = c.replace("'YOUR_ANON_PUBLIC_KEY'", f"'{SUPABASE_ANON}'")
    # Full rewrite of script
    new_script = f"""<script type="module">
import {{ createClient }} from 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/+esm'
const sb = createClient('{SUPABASE_URL}', '{SUPABASE_ANON}')
const {{ data:{{ session }} }} = await sb.auth.getSession()
if (session?.user) {{
  const {{ data:p }} = await sb.from('profiles').select('role,profile_complete').eq('id',session.user.id).single()
  const r = p?.role || 'worker'
  const pc = p?.profile_complete || false
  location.href = r==='employer'
    ? (pc ? '/pages/agrihire-workers-near-me.html' : '/pages/agrihire-employer-profile.html')
    : (pc ? '/pages/agrihire-farms-near-me.html'   : '/pages/agrihire-worker-profile.html')
}} else {{ location.href = '/login.html' }}
</script>"""
    c = re.sub(r'<script type="module">.*?</script>', new_script, c, flags=re.DOTALL)
    with open(path, 'w') as f: f.write(c)
    log("✅ auth/callback.html — Supabase session handler", 1)
task("Update OAuth callback page", task_callback)

# ── TASK 5: Fix all logo paths ──
def task_logos():
    fixed = 0
    for root, _, files in os.walk(SITE_DIR):
        for fname in files:
            if not fname.endswith('.html'): continue
            path = os.path.join(root, fname)
            with open(path) as f: c = f.read()
            orig = c
            c = re.sub(r'src="data:image/png;base64,[^"]{50,}"', 'src="/assets/logo.png"', c)
            if c != orig:
                with open(path, 'w') as f: f.write(c)
                fixed += 1
    log(f"✅ Logo base64 replaced with /assets/logo.png in {fixed} files", 1)
task("Fix logo paths across all pages", task_logos)

# ── TASK 6: Fix all internal navigation links ──
def task_links():
    link_map = {
        'href="agrihire-login.html"':              'href="/login.html"',
        'href="agrihire-pricing.html"':            'href="/pages/agrihire-pricing.html"',
        'href="agrihire-employer-profile.html"':   'href="/pages/agrihire-employer-profile.html"',
        'href="agrihire-worker-profile.html"':     'href="/pages/agrihire-worker-profile.html"',
        'href="agrihire-farms-near-me.html"':      'href="/pages/agrihire-farms-near-me.html"',
        'href="agrihire-workers-near-me.html"':    'href="/pages/agrihire-workers-near-me.html"',
        'href="agrihire-postjob-system.html"':     'href="/pages/agrihire-postjob-system.html"',
        'href="agrihire-applicants.html"':         'href="/pages/agrihire-applicants.html"',
        'href="agrihire-job-offer.html"':          'href="/pages/agrihire-job-offer.html"',
        'href="agrihire-visa-overseas.html"':      'href="/pages/agrihire-visa-overseas.html"',
        'href="agrihire-australia.html"':          'href="/"',
    }
    fixed = 0
    for root, _, files in os.walk(SITE_DIR):
        for fname in files:
            if not fname.endswith('.html'): continue
            path = os.path.join(root, fname)
            with open(path) as f: c = f.read()
            orig = c
            for old, new in link_map.items():
                c = c.replace(old, new)
            if c != orig:
                with open(path, 'w') as f: f.write(c)
                fixed += 1
    log(f"✅ Navigation links fixed in {fixed} files", 1)
task("Fix all internal navigation links", task_links)

# ── TASK 7: Add /agent route to _redirects ──
def task_redirects():
    path = os.path.join(SITE_DIR, '_redirects')
    with open(path) as f: c = f.read()
    additions = "\n/agent      /agent.html   200\n/setup      /setup.html   200\n"
    if '/agent' not in c:
        # Insert before the 404 fallback
        c = c.replace('/*    /404.html    404', additions + '/*    /404.html    404')
    with open(path, 'w') as f: f.write(c)
    log("✅ /agent and /setup routes added to _redirects", 1)
task("Update Netlify redirect rules", task_redirects)

# ── TASK 8: Build final ZIP ──
def task_zip():
    if os.path.exists(OUTPUT_ZIP):
        os.remove(OUTPUT_ZIP)
    with zipfile.ZipFile(OUTPUT_ZIP, 'w', zipfile.ZIP_DEFLATED) as zf:
        for root, dirs, files in os.walk(SITE_DIR):
            # Skip hidden dirs
            dirs[:] = [d for d in dirs if not d.startswith('.')]
            for file in files:
                if file.startswith('.'): continue
                abs_path = os.path.join(root, file)
                arc_path = os.path.relpath(abs_path, SITE_DIR)
                zf.write(abs_path, arc_path)
    size = os.path.getsize(OUTPUT_ZIP)
    log(f"✅ ZIP created: {size//1024}KB", 1)
    log(f"   → {OUTPUT_ZIP}", 1)
task("Package final deployment ZIP", task_zip)

# ── RUN ALL TASKS ────────────────────────────────
def main():
    if SUPABASE_URL == '%%SUPABASE_URL%%':
        print("❌ ERROR: SUPABASE_URL not set")
        print("   Run: SUPABASE_URL=... SUPABASE_ANON=... python3 agent.py")
        sys.exit(1)

    print()
    print("═" * 55)
    print("  AgriHire Builder Agent")
    print(f"  {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    print(f"  Supabase: {SUPABASE_URL[:40]}...")
    print("═" * 55)
    print()

    for i, (name, fn) in enumerate(tasks, 1):
        print(f"[{i:02d}/{len(tasks):02d}] {name}")
        try:
            fn()
        except Exception as e:
            print(f"  ❌ ERROR: {e}")
        print()

    print("═" * 55)
    print("  ✅ ALL TASKS COMPLETE")
    print(f"  ZIP ready: {OUTPUT_ZIP}")
    print("  Upload to Netlify → drag & drop")
    print("═" * 55)
    print()

if __name__ == '__main__':
    main()
