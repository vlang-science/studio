var ve=Object.defineProperty;var he=(e,t,i)=>t in e?ve(e,t,{enumerable:!0,configurable:!0,writable:!0,value:i}):e[t]=i;var U=(e,t,i)=>he(e,typeof t!="symbol"?t+"":t,i);(function(){const t=document.createElement("link").relList;if(t&&t.supports&&t.supports("modulepreload"))return;for(const r of document.querySelectorAll('link[rel="modulepreload"]'))a(r);new MutationObserver(r=>{for(const o of r)if(o.type==="childList")for(const m of o.addedNodes)m.tagName==="LINK"&&m.rel==="modulepreload"&&a(m)}).observe(document,{childList:!0,subtree:!0});function i(r){const o={};return r.integrity&&(o.integrity=r.integrity),r.referrerPolicy&&(o.referrerPolicy=r.referrerPolicy),r.crossOrigin==="use-credentials"?o.credentials="include":r.crossOrigin==="anonymous"?o.credentials="omit":o.credentials="same-origin",o}function a(r){if(r.ep)return;r.ep=!0;const o=i(r);fetch(r.href,o)}})();class b extends Error{constructor(i,a,r){super(a);U(this,"code");U(this,"cause");this.name="VulpiError",this.code=i,this.cause=r==null?void 0:r.cause}}let te=0;function we(e){return te+=1,`${e}-${Date.now().toString(36)}-${te.toString(36)}`}function pe(){var t;const e=globalThis;return((t=e.window)==null?void 0:t.__vulpi__)??e.__vulpi__}function W(){const e=pe();if(!e||typeof e.invoke!="function")throw new b("bridge_unavailable","Vulpi bridge unavailable: window.__vulpi__ is not present. Run inside a Vulpi webview or install createMockBridge() from @vulpi-apps/test.");return e}function D(){try{return W(),!0}catch{return!1}}function ne(e,t){try{if(typeof e.cancel=="function"){Promise.resolve(e.cancel(t)).catch(()=>!1);return}e.invoke("ipc.cancel",t).catch(()=>!1)}catch{}}const V=typeof TextEncoder=="function"?new TextEncoder:null;function ke(e){if(V)return V.encode(e).byteLength;const t=globalThis.Buffer;return typeof(t==null?void 0:t.byteLength)=="function"?t.byteLength(e,"utf8"):e.length}function $e(e,t,i){var r;const a=(r=e.limits)==null?void 0:r.maxPayloadBytes;if(typeof a=="number"&&Number.isFinite(a)&&a>0&&i>a)throw new b("payload_too_large",`payload_too_large: "${t}" payload (${i} bytes) exceeds maxPayloadBytes (${a})`)}function _e(){var a;const e=globalThis,t=pe(),i=((a=e.window)==null?void 0:a.__vulpi_frame_token__)??e.__vulpi_frame_token__??(t==null?void 0:t.frameToken);if(typeof i=="string"&&i.length>0)return i}function F(e){return e.startsWith(Ee)||/^https?:\/\/vulpi\.localhost\/ipc-bin\//i.test(e)}function xe(e){var r,o;if(!e||typeof e.get!="function")return null;const t=((r=e.get("content-encoding"))==null?void 0:r.trim().toLowerCase())??"";if(t.length>0&&t!=="identity")return null;const i=((o=e.get("content-length"))==null?void 0:o.trim())??"";if(!/^\d+$/.test(i))return null;const a=Number(i);return!Number.isSafeInteger(a)||a<0?null:a}async function Se(e,t="readResponseBytes"){const i=xe(e.headers),a=e.body;if(!a||typeof a.getReader!="function"){const o=new Uint8Array(await e.arrayBuffer());if(i!==null&&o.byteLength<i)throw new b("invalid_response",`${t}: short binary response (expected ${i} bytes, got ${o.byteLength})`);return o}const r=a.getReader();try{if(i!==null){let p=new Uint8Array(i),u=0;for(;;){const{done:g,value:w}=await r.read();if(g)break;if(!w||w.byteLength===0)continue;const _=w instanceof Uint8Array?w:new Uint8Array(w.buffer,w.byteOffset,w.byteLength);if(u+_.byteLength>p.byteLength){const P=Math.max(p.byteLength*2,u+_.byteLength,1),C=new Uint8Array(P);C.set(p.subarray(0,u),0),p=C}p.set(_,u),u+=_.byteLength}if(u<i)throw new b("invalid_response",`${t}: short binary response (expected ${i} bytes, got ${u})`);return u===p.byteLength?p:p.subarray(0,u)}const o=[];let m=0;for(;;){const{done:p,value:u}=await r.read();if(p)break;if(!u||u.byteLength===0)continue;const g=u instanceof Uint8Array?u:new Uint8Array(u.buffer,u.byteOffset,u.byteLength);o.push(g),m+=g.byteLength}if(o.length===0)return new Uint8Array(0);if(o.length===1)return o[0];const f=new Uint8Array(m);let h=0;for(const p of o)f.set(p,h),h+=p.byteLength;return f}finally{try{r.releaseLock()}catch{}}}async function G(e){const t=globalThis.fetch;if(typeof t!="function")throw new b("invalid_response",`fetch is unavailable to resolve binary IPC URL "${e}"`);const i=_e(),a=i?await t(e,{headers:{"X-Vulpi-Frame-Token":i}}):await t(e);if(!a.ok)throw new b("invalid_response",`failed to fetch binary IPC URL "${e}": HTTP ${a.status}`);return Se(a,`fetchBinaryResource("${e}")`)}function ie(e,t){if(typeof e.__vulpi_bin_uri=="string")return e.__vulpi_bin_uri;if(typeof e.binary_url=="string")return e.binary_url;if(t&&typeof e.url=="string")return e.url}async function ae(e,t){if((t==null?void 0:t.responseType)==="json")return e;const i=(t==null?void 0:t.responseType)==="bytes";if(e instanceof Uint8Array)return e;if(e instanceof ArrayBuffer)return new Uint8Array(e);if(ArrayBuffer.isView(e))return new Uint8Array(e.buffer,e.byteOffset,e.byteLength);if(typeof e=="string"){const a=e.trim();if(F(a))return await G(a);if(a.startsWith("{"))try{const r=JSON.parse(a);if(r&&typeof r=="object"&&!Array.isArray(r)){const o=ie(r,i);if(o&&F(o))return await G(o);if(i&&typeof r.data_b64=="string")return j(r.data_b64)}}catch(r){if(r instanceof b)throw r}return i?e.length===0?new Uint8Array(0):V?V.encode(e):new TextEncoder().encode(e):e}if(e&&typeof e=="object"&&!Array.isArray(e)){const a=e,r=ie(a,i);if(r&&F(r))return await G(r);if(i&&typeof a.data_b64=="string")return j(a.data_b64)}if(!i)return e;throw new b("invalid_response","invoke: expected binary response payload",{cause:e})}async function E(e,t,i){var h;if(typeof e!="string"||e.length===0)throw new b("invalid_argument","invoke: command must be a non-empty string");if((h=i==null?void 0:i.signal)!=null&&h.aborted)throw new b("aborted",`invoke("${e}"): request aborted`,{cause:i.signal.reason});const a=W();if(t!==void 0){const p=typeof t=="string"?t:JSON.stringify(t);typeof p=="string"&&$e(a,e,ke(p))}const r=typeof(i==null?void 0:i.timeoutMs)=="number"&&i.timeoutMs>0?i.timeoutMs:void 0,o=i==null?void 0:i.signal;if(r===void 0&&o===void 0){const p=await(i?a.invoke(e,t,i):a.invoke(e,t));return await ae(p,i)}const m=(i==null?void 0:i.requestId)??we("vulpi"),f=await new Promise((p,u)=>{let g=!1,w;const _=()=>{w!==void 0&&(clearTimeout(w),w=void 0),o&&P&&o.removeEventListener("abort",P)},P=o?()=>{g||(g=!0,_(),ne(a,m),u(new b("aborted",`invoke("${e}"): request aborted`,{cause:o.reason})))}:void 0;o&&P&&o.addEventListener("abort",P,{once:!0}),r!==void 0&&(w=setTimeout(()=>{g||(g=!0,_(),ne(a,m),u(new b("timeout",`invoke("${e}"): request timed out after ${r}ms`)))},r)),Promise.resolve().then(()=>a.invoke(e,t,{...i,requestId:m})).then(C=>{g||(g=!0,_(),p(C))},C=>{g||(g=!0,_(),u(C))})});return await ae(f,i)}const Ee="vulpi://ipc-bin/";function re(e){const t=globalThis.Buffer;if(typeof(t==null?void 0:t.from)=="function")return t.from(e.buffer,e.byteOffset,e.byteLength).toString("base64");let i="";const a=32768;for(let r=0;r<e.length;r+=a){const o=e.subarray(r,r+a);i+=String.fromCharCode(...o)}return btoa(i)}function j(e){const t=globalThis.Buffer;if(typeof(t==null?void 0:t.from)=="function"){const r=t.from(e,"base64");return new Uint8Array(r.buffer,r.byteOffset,r.byteLength)}const i=atob(e),a=new Uint8Array(i.length);for(let r=0;r<i.length;r+=1)a[r]=i.charCodeAt(r);return a}function Te(e,t){if(e.length===0)throw new b("invalid_argument","listen: event must be a non-empty string");if(typeof t!="function")throw new b("invalid_argument","listen: handler must be a function");const i=W(),a=i.listen??i.on;if(typeof a!="function")throw new b("bridge_unavailable","Vulpi bridge unavailable: bridge does not implement listen(event, handler)");let r,o=!1;const m=p=>{o||t(p)},f=a.call(i,e,m);f instanceof Promise?f.then(p=>{o?p():r=p},()=>{}):r=f;let h=!0;return()=>{h&&(h=!1,o=!0,r==null||r())}}function q(e,t){if(typeof e=="string")try{return JSON.parse(e)}catch(i){throw new b("invalid_response",`${t}: invalid JSON response`,{cause:i})}if(e!==null&&typeof e=="object")return e;throw new b("invalid_response",`${t}: unexpected response`,{cause:e})}async function Le(){const e=await E("clipboard.read_text");return q(e,"clipboard.read_text")}async function Pe(e){if(typeof e!="string")throw new b("invalid_argument","clipboard.write_text: text must be a string");await E("clipboard.write_text",JSON.stringify({text:e}))}async function Ce(){const e=await E("clipboard.read_html");return q(e,"clipboard.read_html")}async function Ae(e,t=""){if(typeof e!="string")throw new b("invalid_argument","clipboard.write_html: html must be a string");if(typeof t!="string")throw new b("invalid_argument","clipboard.write_html: altText must be a string");await E("clipboard.write_html",JSON.stringify({html:e,alt_text:t}))}async function Oe(){const e=await E("clipboard.read_image"),t=q(e,"clipboard.read_image"),i=t.has_image&&typeof t.png_b64=="string"&&t.png_b64.length>0?j(t.png_b64):new Uint8Array(0);return{has_image:!!t.has_image,width:Number(t.width??0),height:Number(t.height??0),png:i,size:Number(t.size??i.byteLength)}}async function Ie(e){if(!e||typeof e!="object")throw new b("invalid_argument","clipboard.write_image: image must be an object");if("png"in e){const t=e.png instanceof Uint8Array?e.png:new Uint8Array(e.png);await E("clipboard.write_image",JSON.stringify({png_b64:re(t)}));return}if("rgba"in e){if(!Number.isInteger(e.width)||e.width<=0||!Number.isInteger(e.height)||e.height<=0)throw new b("invalid_argument","clipboard.write_image: width and height must be positive integers");const t=e.rgba instanceof Uint8Array?e.rgba:new Uint8Array(e.rgba);await E("clipboard.write_image",JSON.stringify({rgba_b64:re(t),width:e.width,height:e.height}));return}throw new b("invalid_argument","clipboard.write_image: expected { png } or { rgba, width, height }")}async function Me(){await E("clipboard.clear")}const Be={readText:Le,writeText:Pe,readHtml:Ce,writeHtml:Ae,readImage:Oe,writeImage:Ie,clear:Me};async function Ne(e={}){return E("printing.print",JSON.stringify(e))}async function Re(e={}){const t=await E("printing.export_pdf",JSON.stringify(e));let i=t;if(typeof t=="string")try{i=JSON.parse(t)}catch(r){throw new b("invalid_response","printing.export_pdf: bridge returned invalid JSON",{cause:r})}if(!i||typeof i!="object"||Array.isArray(i))throw new b("invalid_response","printing.export_pdf: bridge returned a non-object result",{cause:t});const a=i;return typeof a.data_b64=="string"&&!a.bytes?{...a,bytes:j(a.data_b64)}:a}const oe={print:Ne,exportPdf:Re};function x(){return D()}async function T(e,t,i){return await E(e,t??"",i)}function Ve(e,t){return D()?Te(e,t):()=>{}}async function se(e){var t;if(D())try{return await Be.writeText(e),!0}catch{}if(typeof navigator<"u"&&((t=navigator.clipboard)!=null&&t.writeText))try{return await navigator.clipboard.writeText(e),!0}catch{return!1}return!1}async function je(){if(D())try{const e=await oe.exportPdf({window:"main",pageSize:"A4"});return e.path?`Exported PDF via Vulpi printing: ${e.path}`:"Triggered native Vulpi PDF export."}catch{try{return await oe.print({window:"main"}),"Opened native Vulpi print dialog."}catch{}}return typeof window<"u"&&typeof window.print=="function"?(window.print(),"Opened browser print / Save as PDF dialog."):"Print export unavailable in headless environment."}function A(e){return typeof e=="string"?JSON.parse(e):e}async function De(e,t="GET",i){const a={method:t,headers:{"Content-Type":"application/json"}};i!==void 0&&t==="POST"&&(a.body=typeof i=="string"?i:JSON.stringify(i));const r=await fetch(e,a),o=await r.text();if(!r.ok)throw new Error(o||`HTTP ${r.status}`);return JSON.parse(o)}async function v(e,t,i,a="GET",r,o=15e3){if(x()){const m=await T(e,t,{timeoutMs:o});return A(m)}return De(i,a,r??t)}async function ue(){return v("studio.health","","/health","GET")}async function Je(){return v("studio.kernels.list","","/api/kernels","GET")}async function Ue(){return v("studio.templates.list","","/api/templates","GET")}async function Fe(e){return v("studio.templates.load",{template_id:e},"/api/templates/load","POST",{template_id:e},3e4)}async function Ge(){return v("studio.notebook.get","","/api/notebook","GET")}async function We(e){return(await v("studio.notebook.add_cell",e,"/api/notebook/add-cell","POST",e)).notebook}async function qe(e,t,i){return(await v("studio.notebook.update_cell",{id:e,params:t,source:i},"/api/notebook/update-cell","POST",{id:e,params:t,source:i})).notebook}async function He(e,t=!0){return v("studio.notebook.run",{only_dirty:e,parallel:t},"/api/notebook/run","POST",{only_dirty:e,parallel:t},3e4)}async function ze(e=""){return v("studio.notebook.export_bundle",{embed_title:e,include_svg_previews:!0},"/api/notebook/export-bundle","GET",void 0,3e4)}async function Qe(e=""){if(x()){const i=await T("studio.notebook.export_report",{embed_title:e,include_svg_previews:!0},{timeoutMs:3e4});return A(i).html}return(await fetch("/api/notebook/export-report")).text()}async function Ke(){if(x()){const t=await T("studio.notebook.export_ipynb","",{timeoutMs:15e3});return typeof t=="string"?t:JSON.stringify(t,null,2)}return(await fetch("/api/notebook/export-ipynb")).text()}async function Xe(e){return(await v("studio.notebook.import_ipynb",{ipynb_json:e},"/api/notebook/import-ipynb","POST",{ipynb_json:e})).notebook}async function I(){return v("studio.pipeline.get","","/api/pipeline","GET")}async function Ze(e){return v("studio.pipeline.run",e,"/api/pipeline/run","POST",e,3e4)}async function Ye(e){return(await v("studio.pipeline.to_notebook",e,"/api/pipeline/to-notebook","POST",e)).notebook}async function N(){return v("studio.experiments.list","","/api/experiments","GET")}async function et(){x()&&await T("studio.experiments.clear","",{timeoutMs:5e3})}async function tt(){return v("studio.mcp.list_tools","","/api/mcp/tools","GET")}async function nt(e,t){return v("studio.mcp.call_tool",{name:e,arguments:t},"/api/mcp/call","POST",{name:e,arguments:t},3e4)}async function it(){return v("studio.mcp.list_ui","","/api/mcp/ui","GET")}async function at(e){if(x()){const a=await T("studio.mcp.read_ui",{slug:e},{timeoutMs:1e4});return A(a)}const i=await(await fetch(`/api/mcp/ui/${encodeURIComponent(e)}`)).text();return{slug:e,csp:"default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'",html:i}}async function rt(){if(x()){const t=await T("studio.mcp.server_card","",{timeoutMs:5e3});return typeof t=="string"?t:JSON.stringify(t,null,2)}return(await fetch("/.well-known/mcp/server-card.json")).text()}async function ot(){if(x()){const t=await T("studio.security.status","",{timeoutMs:5e3});return A(t)}const e=await ue();return{require_sandbox:!0,freeze_prototype:!0,bridge_main_frame_only:!0,deep_link_scheme:"vlang-studio",file_associations:[".vnb.json",".ipynb",".csv",".parquet",".arrow",".gguf"],wired_plugins:e.wired_plugins??["loopback-http-mode"],windows:{main_commands:0,inspector_commands:0,mcp_app_commands:0},sandbox:e.sandbox}}async function st(e){if(!x())throw new Error("Persistent desktop workspaces require Vulpi Desktop mode.");const t=await T("studio.workspace.save",{name:e},{timeoutMs:1e4});return A(t)}async function lt(e){if(!x())throw new Error("Persistent desktop workspaces require Vulpi Desktop mode.");const t=await T("studio.workspace.load",{name:e},{timeoutMs:1e4});return A(t).notebook}async function me(){if(!x())return[];const e=await T("studio.workspace.list","",{timeoutMs:5e3});return A(e)}async function ct(){if(!x())return JSON.stringify({backend:"browser-bounded-console",witty_vt:!1});try{const e=await T("terminal.engine_info","{}",{timeoutMs:5e3});return typeof e=="string"?e:JSON.stringify(e)}catch(e){return JSON.stringify({backend:"confined-disabled",error:String(e)})}}function dt(e){return Ve("studio:notebook_updated",t=>{try{const i=A(t);e(i)}catch{}})}const n={tab:"hub",theme:"auto",health:null,kernels:[],templates:[],notebook:null,pipeline:null,experiments:[],mcpTools:[],mcpViews:[],selectedMcpTool:"vsl_solve_linear",mcpArgsJson:'{"a":[[4,1],[1,3]],"b":[5,4]}',mcpLastOutput:"",selectedMcpViewSlug:"workbench",mcpViewHtml:"",serverCardJson:"",security:null,workspaces:[],statusMessage:"Initializing Vlang Science Studio v0.3.0...",statusIsError:!1,terminalOpen:!1,terminalLog:["Vlang Science Studio Witty Terminal ready. Type 'help' or run bounded commands."],terminalEngine:"initializing",paletteOpen:!1,paletteQuery:"",exportPreview:""},pt=[{id:"vsl",name:"VSL",desc:"Linear algebra, ODE RK45, 1D FFT, statistics, roots & classical ML"},{id:"vtl",name:"VTL",desc:"Tensors, SVD, covariance, autograd gradcheck & layer FLOPs"},{id:"vdl",name:"VDL",desc:"Columnar DataFrames, LazyFrame plans, HyperLogLog & SpaceSaving sketches"},{id:"vql",name:"VQL",desc:"Statevector, density matrix + Kraus noise, OpenQASM 3, QEC & VQE/QAOA"},{id:"vpqc",name:"VPQC",desc:"Zero-secret FIPS 203/204/205 self-test & NIST IR 8547 migration audit"},{id:"llama",name:"llama.v",desc:"GGUF v2/v3 inspection & quantization / GQA KV-cache VRAM budgets"},{id:"langchainv",name:"LangChainV",desc:"Redacted prompts, LSH/SimHash deduplication & OTLP eval traces"},{id:"vsciml",name:"VSciML",desc:"1D Poisson & Heat PINNs, Neural ODE adjoints, SINDy & Laplace UQ"},{id:"vsim",name:"VSim",desc:"Simulation-only CartPole LQR, DoublePendulum, MPC & RL safety envelopes"},{id:"mcp",name:"Science-MCP",desc:"Embedded 32 bounded MCP tools + 10 WCAG 2.2 AA ui:// MCP Apps"}];function s(e){return String(e).replaceAll("&","&amp;").replaceAll("<","&lt;").replaceAll(">","&gt;").replaceAll('"',"&quot;")}function d(e,t=!1){n.statusMessage=e,n.statusIsError=t,k()}function le(e){n.theme=e;const t=document.documentElement;t.classList.remove("theme-light","theme-dark","theme-hc"),e==="light"&&t.classList.add("theme-light"),e==="dark"&&t.classList.add("theme-dark"),e==="hc"&&t.classList.add("theme-hc"),k()}async function be(){try{const[e,t,i,a,r,o,m,f,h,p,u]=await Promise.all([ue(),Je(),Ue(),Ge(),I(),N(),tt(),it(),ot(),me(),ct()]);n.health=e,n.kernels=t,n.templates=i,n.notebook=a,n.pipeline=r,n.experiments=o,n.mcpTools=m,n.mcpViews=f,n.security=h,n.workspaces=p,n.terminalEngine=u;try{n.serverCardJson=await rt()}catch{n.serverCardJson=""}const g=x()?"Vulpi v0.25.0 Native Desktop":"Loopback Browser Mode";d(`Ready (${g}) - ${t.length} kernels, ${m.length} MCP tools, ${f.length} MCP Apps, ${i.length} domain templates.`)}catch(e){d(`Startup notice: ${String(e)}`,!0)}}async function ce(e){try{d(`Loading starter template ${e}...`);const t=await Fe(e);n.notebook=t.notebook,n.pipeline=await I(),n.experiments=await N(),n.tab="notebook",d(`Loaded template '${t.notebook.title}' (${t.summary.executed_cells.length} cells executed in ${t.summary.total_ms.toFixed(1)} ms).`)}catch(t){d(`Template load failed: ${String(t)}`,!0)}}async function O(e){try{d(e?"Running dirty cells in parallel waves...":"Running full DAG in parallel waves...");const t=await He(e,!0);n.notebook=t.notebook,n.pipeline=await I(),n.experiments=await N(),d(`Executed ${t.summary.executed_cells.length} cell(s), skipped ${t.summary.skipped_cells.length}, in ${t.summary.total_ms.toFixed(2)} ms.`)}catch(t){d(`Notebook run failed: ${String(t)}`,!0)}}async function de(){if(n.pipeline)try{d(`Executing visual pipeline '${n.pipeline.title}'...`);const e=await Ze(n.pipeline);n.pipeline=e.pipeline,n.experiments=await N(),d(`Visual pipeline ran ${e.order.length} nodes in ${e.summary.total_ms.toFixed(2)} ms (${e.order.join(" -> ")}).`)}catch(e){d(`Pipeline execution failed: ${String(e)}`,!0)}}async function ut(){if(n.pipeline)try{n.notebook=await Ye(n.pipeline),n.tab="notebook",d("Converted Visual Pipeline to Reactive Notebook (.vnb.json).")}catch(e){d(`Conversion failed: ${String(e)}`,!0)}}async function fe(e){n.selectedMcpViewSlug=e;try{const t=await at(e);n.mcpViewHtml=t.html,d(`Loaded sandboxed MCP App ui://vlang-science/${e} (zero network CSP).`)}catch(t){d(`Failed to load MCP App ${e}: ${String(t)}`,!0)}}async function mt(){try{d(`Calling Science-MCP tool '${n.selectedMcpTool}'...`);const e=await nt(n.selectedMcpTool,n.mcpArgsJson);if(n.mcpLastOutput=e.result,e.ui_uri&&e.ui_uri.startsWith("ui://vlang-science/")){const t=e.ui_uri.replace("ui://vlang-science/","");await fe(t);const i=document.getElementById("mcp-app-frame");if(i){const a=()=>{var r;(r=i.contentWindow)==null||r.postMessage({jsonrpc:"2.0",method:"ui/notifications/tool-result",params:{tool:e.tool,content:[{type:"text",text:e.result}]}},"*")};i.addEventListener("load",a,{once:!0})}}d(`Science-MCP tool '${e.tool}' completed cleanly.`)}catch(e){d(`MCP tool error: ${String(e)}`,!0)}}function bt(e){const t=e.trim();t&&(n.terminalLog.push(`$ ${t}`),t==="help"?n.terminalLog.push("Commands: help | status | kernels | mcp-tools | templates | clear"):t==="clear"?n.terminalLog=[]:t==="status"?n.terminalLog.push(`Studio v0.3.0 | engine=${n.terminalEngine} | kernels=${n.kernels.length} | mcp_tools=${n.mcpTools.length}`):t==="kernels"?n.terminalLog.push(n.kernels.map(i=>`${i.id} [${i.domain}]`).join(`
`)):t==="mcp-tools"?n.terminalLog.push(n.mcpTools.map(i=>`${i.name} -> ${i.ui_uri}`).join(`
`)):t==="templates"?n.terminalLog.push(n.templates.map(i=>`${i.id}: ${i.title}`).join(`
`)):n.terminalLog.push(`Bounded console: '${t}' is not a built-in workbench command. Use Vulpi Desktop terminal capability for confined OS shells.`),k())}function ft(){var a;const e=n.health,t=pt.map(r=>{const o=n.kernels.filter(f=>f.domain===r.id).length,m=n.templates.find(f=>f.domain===r.id);return`
      <article class="card">
        <div style="display:flex;justify-content:space-between;align-items:center;gap:0.5rem;">
          <h3>${s(r.name)}</h3>
          <span class="pill pill-accent">${o} kernels</span>
        </div>
        <p class="muted">${s(r.desc)}</p>
        ${m?`<button class="btn btn-primary btn-sm" data-load-template="${s(m.id)}">Launch 1-Click Starter</button>`:'<button class="btn btn-sm" data-switch-tab="mcp">Open MCP Tools</button>'}
      </article>
    `}).join(""),i=n.templates.map(r=>`
      <article class="card">
        <div style="display:flex;justify-content:space-between;align-items:center;gap:0.4rem;">
          <h4>${s(r.title)}</h4>
          <span class="pill">${s(r.domain)}</span>
        </div>
        <p class="muted">${s(r.description)}</p>
        <div style="display:flex;gap:0.45rem;flex-wrap:wrap;align-items:center;">
          <button class="btn btn-primary btn-sm" data-load-template="${s(r.id)}">Run Template</button>
          <span class="muted">${r.pipeline.nodes.length} nodes</span>
        </div>
      </article>
    `).join("");return`
    <section aria-label="Ecosystem Overview">
      <div class="metric-strip">
        <div class="metric-tile"><div class="metric-val">${(e==null?void 0:e.kernel_count)??n.kernels.length}</div><div class="muted">Bounded Kernels</div></div>
        <div class="metric-tile"><div class="metric-val">${(e==null?void 0:e.mcp_tool_count)??n.mcpTools.length}</div><div class="muted">Science-MCP Tools</div></div>
        <div class="metric-tile"><div class="metric-val">${(e==null?void 0:e.mcp_ui_count)??n.mcpViews.length}</div><div class="muted">WCAG MCP Apps</div></div>
        <div class="metric-tile"><div class="metric-val">${n.templates.length}</div><div class="muted">10-Domain Starters</div></div>
        <div class="metric-tile"><div class="metric-val">${((a=e==null?void 0:e.wired_plugins)==null?void 0:a.length)??0}</div><div class="muted">Vulpi v0.25 Plugins</div></div>
      </div>

      <h2 style="margin:0 0 0.6rem 0;font-size:1.1rem;">10-Domain Vlang Science Ecosystem Hub</h2>
      <div class="grid-cards" style="margin-bottom:1.4rem;">${t}</div>

      <h2 style="margin:0 0 0.6rem 0;font-size:1.1rem;">1-Click Starter Template Gallery</h2>
      <div class="grid-cards">${i}</div>
    </section>
  `}function yt(){const e=n.pipeline;if(!e)return'<div class="card"><p class="muted">No visual pipeline loaded yet.</p></div>';const t=n.kernels.map(o=>`<option value="${s(o.id)}">[${s(o.domain)}] ${s(o.id)}</option>`).join(""),i=e.nodes.map(o=>`<option value="${s(o.id)}">${s(o.id)} (${s(o.label)})</option>`).join(""),a=e.nodes.map(o=>{var h,p;const m=e.edges.filter(u=>u.to_node===o.id).map(u=>u.from_node),f=o.kernel.startsWith("vsim.");return`
        <article class="pipeline-node ${s(o.status)}">
          <div style="display:flex;justify-content:space-between;align-items:center;gap:0.4rem;">
            <strong>${s(o.label||o.id)}</strong>
            <span class="pill ${o.status==="executed"?"pill-ok":""}">${s(o.status)}</span>
          </div>
          <div class="muted" style="margin:0.25rem 0;"><code>${s(o.kernel)}</code> (${s(o.domain)})</div>
          <div class="muted">Inputs: ${m.length?s(m.join(", ")):"root"}</div>
          ${f?'<div style="margin-top:0.3rem;"><span class="pill pill-ok">simulation_only: true</span></div>':""}
          ${(h=o.output)!=null&&h.text?`<p class="muted" style="margin:0.45rem 0 0 0;">${s(o.output.text)}</p>`:""}
          ${(p=o.output)!=null&&p.svg?`<div class="cell-svg">${o.output.svg}</div>`:""}
        </article>
      `}).join(""),r=e.edges.length?e.edges.map(o=>`${o.from_node} -> ${o.to_node}`).join(" | "):"No edges yet (independent parallel roots)";return`
    <section class="split-layout" aria-label="Visual Node-Flow Pipeline Builder">
      <aside class="card">
        <h3>Add Pipeline Node</h3>
        <div class="field">
          <label for="pipe-node-id">Node ID</label>
          <input id="pipe-node-id" placeholder="node_fft_1" />
        </div>
        <div class="field">
          <label for="pipe-node-label">Label</label>
          <input id="pipe-node-label" placeholder="Spectral Analysis" />
        </div>
        <div class="field">
          <label for="pipe-node-kernel">Typed Domain Kernel (36 available)</label>
          <select id="pipe-node-kernel">${t}</select>
        </div>
        <div class="field">
          <label for="pipe-node-parent">Connect From Upstream Node (optional)</label>
          <select id="pipe-node-parent"><option value="">(root node)</option>${i}</select>
        </div>
        <div style="display:flex;gap:0.45rem;flex-wrap:wrap;">
          <button class="btn btn-primary" id="btn-pipe-add-node">Add Node</button>
          <button class="btn" id="btn-pipe-run">Run Pipeline</button>
          <button class="btn" id="btn-pipe-to-nb">Convert to Notebook</button>
        </div>
      </aside>
      <div>
        <div class="card" style="margin-bottom:0.85rem;">
          <div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.5rem;">
            <div>
              <h3 style="margin:0;">${s(e.title)}</h3>
              <div class="muted">DAG Edges: ${s(r)}</div>
            </div>
            <div style="display:flex;gap:0.45rem;">
              <button class="btn btn-primary btn-sm" id="btn-pipe-run-top">Run Parallel DAG</button>
              <button class="btn btn-sm" id="btn-pipe-sync-nb">Sync From Notebook</button>
            </div>
          </div>
        </div>
        <div class="pipeline-canvas-wrap">
          <div class="pipeline-node-grid">${a}</div>
        </div>
      </div>
    </section>
  `}function gt(){const e=n.notebook;if(!e)return'<div class="card"><p class="muted">No active notebook.</p></div>';const t=n.kernels.map(a=>`<option value="${s(a.id)}">[${s(a.domain)}] ${s(a.id)}</option>`).join(""),i=e.cells.map(a=>{const r=a.status==="executed"?"pill-ok":a.status==="failed"?"pill-warn":"",o=a.kernel.startsWith("vsim."),m=a.kernel.startsWith("vpqc.")||a.kernel==="viz.pqc_risk";return`
        <article class="cell-card">
          <div class="cell-header">
            <div>
              <strong>${s(a.title||a.id)}</strong>
              <code style="margin-left:0.45rem;">${s(a.kernel)}</code>
              <span class="pill ${r}" style="margin-left:0.4rem;">${s(a.status)}</span>
              ${o?'<span class="pill pill-ok" style="margin-left:0.35rem;">simulation_only</span>':""}
              ${m?'<span class="pill pill-accent" style="margin-left:0.35rem;">zero-secret</span>':""}
            </div>
            <div class="muted">
              id: <code>${s(a.id)}</code>
              ${a.depends_on.length?` | deps: ${s(a.depends_on.join(", "))}`:""}
              ${a.output.exec_ms?` | ${a.output.exec_ms.toFixed(2)} ms`:""}
            </div>
          </div>
          ${a.source?`<pre class="code-block">${s(a.source)}</pre>`:""}
          ${a.output.text?`<p style="margin:0.45rem 0;">${s(a.output.text)}</p>`:""}
          ${a.output.svg?`<div class="cell-svg">${a.output.svg}</div>`:""}
          ${a.output.json_payload?`<details><summary class="muted">Structured JSON Output (${a.output.byte_len} bytes)</summary><pre class="code-block">${s(a.output.json_payload)}</pre></details>`:""}
          <div style="display:flex;gap:0.45rem;margin-top:0.5rem;flex-wrap:wrap;">
            <button class="btn btn-sm" data-copy-cell="${s(a.id)}">Copy Output</button>
            <button class="btn btn-sm" data-mark-dirty="${s(a.id)}">Re-evaluate Cell</button>
          </div>
        </article>
      `}).join("");return`
    <section class="split-layout" aria-label="Reactive Notebook Workbench">
      <aside class="card">
        <h3>Add Reactive Cell</h3>
        <div class="field">
          <label for="cell-id">Cell ID</label>
          <input id="cell-id" placeholder="fft_check" />
        </div>
        <div class="field">
          <label for="cell-title">Title</label>
          <input id="cell-title" placeholder="FFT Spectrum Analysis" />
        </div>
        <div class="field">
          <label for="cell-kernel">Kernel (36 domains)</label>
          <select id="cell-kernel">${t}</select>
        </div>
        <div class="field">
          <label for="cell-deps">Depends On (comma-separated)</label>
          <input id="cell-deps" placeholder="ode_sim" />
        </div>
        <div class="field">
          <label for="cell-source">Markdown or JSON Args</label>
          <textarea id="cell-source" rows="3" placeholder="Optional markdown or JSON parameters"></textarea>
        </div>
        <button class="btn btn-primary" id="btn-add-cell">Add Cell to DAG</button>

        <hr style="border:none;border-top:1px solid var(--vs-border);margin:1rem 0;" />
        <h3>Export &amp; Interop</h3>
        <div style="display:flex;flex-direction:column;gap:0.45rem;">
          <button class="btn btn-sm" id="btn-export-ipynb">Export Jupyter .ipynb</button>
          <button class="btn btn-sm" id="btn-export-static">Export Static Portal Bundle</button>
          <button class="btn btn-sm" id="btn-export-pdf">Print / Export PDF Report</button>
          <button class="btn btn-sm" id="btn-save-ws">Save Desktop Workspace</button>
        </div>
        ${n.workspaces.length?`<div style="margin-top:0.7rem;"><div class="muted">Saved Workspaces:</div>${n.workspaces.map(a=>`<button class="btn btn-sm" style="margin:0.2rem 0.2rem 0 0;" data-load-ws="${s(a)}">${s(a)}</button>`).join("")}</div>`:""}
      </aside>
      <div>
        <div class="card" style="margin-bottom:0.85rem;">
          <div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.5rem;">
            <div>
              <h2 style="margin:0;font-size:1.12rem;">${s(e.title)}</h2>
              <div class="muted">${s(e.description)} | ${e.cells.length} cells | schema ${s(e.schema_version)}</div>
            </div>
            <div style="display:flex;gap:0.45rem;flex-wrap:wrap;">
              <button class="btn btn-primary btn-sm" id="btn-run-dirty">Run Dirty</button>
              <button class="btn btn-sm" id="btn-run-all">Run All (Parallel)</button>
            </div>
          </div>
        </div>
        ${n.exportPreview?`<div class="card" style="margin-bottom:0.85rem;"><h4>Export Preview</h4><pre class="code-block">${s(n.exportPreview.slice(0,4e3))}</pre></div>`:""}
        ${i}
      </div>
    </section>
  `}function vt(){const e=n.experiments.slice().reverse().map(t=>`
      <tr>
        <td><code>${s(t.id)}</code></td>
        <td><strong>${s(t.notebook_title)}</strong><div class="muted">${s(t.notebook_id)}</div></td>
        <td>${t.executed_count}</td>
        <td>${t.skipped_count}</td>
        <td>${t.total_ms.toFixed(2)} ms</td>
        <td>${s(t.timestamp_utc)}</td>
      </tr>
    `).join("");return`
    <section class="card" aria-label="Experiment and Run Tracker">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:0.75rem;flex-wrap:wrap;gap:0.5rem;">
        <div>
          <h2 style="margin:0;font-size:1.1rem;">Experiment &amp; Run Tracker</h2>
          <div class="muted">Backed by Vulpi plugin-sql (SQLite named queries &amp; schema migrations) with in-memory fallback.</div>
        </div>
        <button class="btn btn-sm" id="btn-clear-exp">Clear Runs</button>
      </div>
      ${n.experiments.length?`<table class="data-table"><thead><tr><th>Run ID</th><th>Notebook / Pipeline</th><th>Executed</th><th>Skipped</th><th>Duration</th><th>Timestamp (UTC)</th></tr></thead><tbody>${e}</tbody></table>`:'<p class="muted">No experiment runs recorded yet. Run a notebook or pipeline to track metrics and timings.</p>'}
    </section>
  `}function ht(){const e=n.mcpTools.map(a=>`<option value="${s(a.name)}" ${a.name===n.selectedMcpTool?"selected":""}>${s(a.name)} - ${s(a.title)}</option>`).join(""),t=n.mcpViews.map(a=>`<button class="btn btn-sm ${a.slug===n.selectedMcpViewSlug?"btn-primary":""}" data-mcp-view="${s(a.slug)}">${s(a.slug)}</button>`).join(""),i=n.mcpTools.find(a=>a.name===n.selectedMcpTool);return`
    <section class="split-layout" aria-label="Embedded Science-MCP v0.2.0 and MCP Apps">
      <aside class="card">
        <h3>Science-MCP Tool Runner (${n.mcpTools.length} Tools)</h3>
        <div class="field">
          <label for="mcp-tool-select">Bounded Tool</label>
          <select id="mcp-tool-select">${e}</select>
        </div>
        ${i?`<p class="muted">${s(i.description)}</p>`:""}
        <div class="field">
          <label for="mcp-tool-args">JSON Arguments</label>
          <textarea id="mcp-tool-args" rows="6">${s(n.mcpArgsJson)}</textarea>
        </div>
        <button class="btn btn-primary" id="btn-mcp-run">Run MCP Tool</button>
        ${n.mcpLastOutput?`<h4 style="margin-top:0.85rem;">Result</h4><pre class="code-block">${s(n.mcpLastOutput)}</pre>`:""}
      </aside>
      <div class="card">
        <div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:0.5rem;margin-bottom:0.6rem;">
          <div>
            <h3 style="margin:0;">Sandboxed MCP Apps (<code>ui://vlang-science/*</code>)</h3>
            <div class="muted">Rendered inside zero-network isolated sandbox frame with MCP Apps postMessage protocol.</div>
          </div>
        </div>
        <div style="display:flex;gap:0.35rem;flex-wrap:wrap;margin-bottom:0.75rem;">${t}</div>
        ${n.mcpViewHtml?`<iframe id="mcp-app-frame" class="mcp-frame" title="Sandboxed MCP App View" sandbox="allow-scripts" srcdoc="${s(n.mcpViewHtml)}"></iframe>`:'<p class="muted">Select any of the 10 embedded WCAG 2.2 AA MCP App views above (or run an MCP tool) to launch its interactive visualizer.</p>'}
      </div>
    </section>
  `}function wt(){const e=n.security;return`
    <section class="grid-cards" aria-label="Security and Vulpi Diagnostics">
      <article class="card">
        <h3>Hard SandboxPolicy Invariants</h3>
        <ul>
          <li><code>allow_shell</code>: <strong>false</strong></li>
          <li><code>allow_network</code>: <strong>false</strong></li>
          <li><code>allow_arbitrary_codegen</code>: <strong>false</strong></li>
          <li><code>max_cells</code>: <strong>${(e==null?void 0:e.sandbox.max_cells)??64}</strong></li>
          <li><code>require_sandbox</code>: <strong>${String((e==null?void 0:e.require_sandbox)??!0)}</strong></li>
          <li><code>freeze_prototype</code>: <strong>${String((e==null?void 0:e.freeze_prototype)??!0)}</strong></li>
        </ul>
      </article>
      <article class="card">
        <h3>Multi-Window Capability Isolation</h3>
        <ul>
          <li><code>main</code> workbench window: <strong>${(e==null?void 0:e.windows.main_commands)??0}</strong> allowlisted IPC commands</li>
          <li><code>inspector</code> detached popout: <strong>${(e==null?void 0:e.windows.inspector_commands)??0}</strong> read-only commands</li>
          <li><code>mcp-app</code> ChildWebview sandbox: <strong>${(e==null?void 0:e.windows.mcp_app_commands)??0}</strong> MCP-only commands (0 native plugins)</li>
          <li>Deep-link scheme: <code>${s((e==null?void 0:e.deep_link_scheme)??"vlang-studio")}://</code></li>
          <li>File associations: <code>${s(((e==null?void 0:e.file_associations)??[]).join(", "))}</code></li>
        </ul>
      </article>
      <article class="card">
        <h3>Wired Vulpi v0.25.0 Plugins (${(e==null?void 0:e.wired_plugins.length)??0})</h3>
        <div style="display:flex;gap:0.3rem;flex-wrap:wrap;">
          ${((e==null?void 0:e.wired_plugins)??[]).map(t=>`<span class="pill">${s(t)}</span>`).join("")}
        </div>
      </article>
      <article class="card">
        <h3>Embedded Science-MCP Server Card</h3>
        <pre class="code-block">${s(n.serverCardJson||"Server card available at /.well-known/mcp/server-card.json")}</pre>
      </article>
    </section>
  `}function kt(){if(!n.paletteOpen)return"";const e=n.paletteQuery.trim().toLowerCase(),t=[{id:"tab:hub",label:"Go to Ecosystem Hub & Templates",hint:"Tab"},{id:"tab:pipeline",label:"Go to Visual Node-Flow Pipeline",hint:"Tab"},{id:"tab:notebook",label:"Go to Reactive Notebook",hint:"Tab"},{id:"tab:experiments",label:"Go to Experiment & Run Tracker",hint:"Tab"},{id:"tab:mcp",label:"Go to AI & MCP Apps (32 Tools)",hint:"Tab"},{id:"tab:security",label:"Go to Security & Diagnostics",hint:"Tab"},{id:"run:dirty",label:"Run Dirty Notebook Cells (Parallel)",hint:"Run"},{id:"run:all",label:"Run All Notebook Cells (Parallel)",hint:"Run"},{id:"toggle:terminal",label:"Toggle Witty Terminal Drawer",hint:"Terminal"},{id:"theme:light",label:"Switch Theme: Light (WCAG AA)",hint:"Theme"},{id:"theme:dark",label:"Switch Theme: Dark (WCAG AA)",hint:"Theme"},{id:"theme:hc",label:"Switch Theme: High Contrast",hint:"Theme"},...n.templates.map(i=>({id:`tpl:${i.id}`,label:`Load Template: ${i.title}`,hint:i.domain}))].filter(i=>!e||i.label.toLowerCase().includes(e)||i.hint.toLowerCase().includes(e));return`
    <div class="palette-backdrop" id="palette-backdrop" role="dialog" aria-modal="true" aria-label="Command Palette">
      <div class="palette-dialog">
        <input id="palette-input" style="width:100%;padding:0.55rem 0.75rem;border:1px solid var(--vs-border);border-radius:8px;" placeholder="Type a command, tab, theme, or 10-domain starter template..." value="${s(n.paletteQuery)}" />
        <ul class="palette-list">
          ${t.slice(0,14).map(i=>`<li><button class="palette-item" data-palette-action="${s(i.id)}"><span>${s(i.label)}</span><span class="pill">${s(i.hint)}</span></button></li>`).join("")}
        </ul>
      </div>
    </div>
  `}function k(){const e=document.getElementById("app");if(!e)return;const t=[{id:"hub",label:"Ecosystem Hub"},{id:"pipeline",label:"Visual Pipeline"},{id:"notebook",label:"Reactive Notebook"},{id:"experiments",label:`Experiments (${n.experiments.length})`},{id:"mcp",label:`AI & MCP Apps (${n.mcpTools.length})`},{id:"security",label:"Security & Vulpi"}];let i="";n.tab==="hub"?i=ft():n.tab==="pipeline"?i=yt():n.tab==="notebook"?i=gt():n.tab==="experiments"?i=vt():n.tab==="mcp"?i=ht():i=wt(),e.innerHTML=`
    <div class="studio-shell">
      <header class="studio-topbar">
        <div class="brand-group">
          <span class="brand-mark" aria-hidden="true">VS</span>
          <h1 class="brand-title">Vlang Science Studio</h1>
          <span class="pill pill-ok">Hard Sandbox</span>
          <span class="pill pill-accent">Vulpi v0.25 + Science-MCP v0.2</span>
        </div>
        <div class="toolbar-actions">
          <button class="btn btn-primary btn-sm" id="top-run-dirty">Run Dirty</button>
          <button class="btn btn-sm" id="top-palette">Commands (Ctrl+K)</button>
          <button class="btn btn-sm" id="top-terminal">${n.terminalOpen?"Hide":"Show"} Terminal</button>
          <select id="theme-select" aria-label="Color Theme" class="btn btn-sm">
            <option value="auto" ${n.theme==="auto"?"selected":""}>Theme: Auto</option>
            <option value="light" ${n.theme==="light"?"selected":""}>Theme: Light</option>
            <option value="dark" ${n.theme==="dark"?"selected":""}>Theme: Dark</option>
            <option value="hc" ${n.theme==="hc"?"selected":""}>Theme: High Contrast</option>
          </select>
        </div>
      </header>

      <nav class="nav-tabs" role="tablist" aria-label="Studio Workbench Sections">
        ${t.map(a=>`<button class="nav-tab" role="tab" aria-selected="${n.tab===a.id?"true":"false"}" data-switch-tab="${a.id}">${s(a.label)}</button>`).join("")}
      </nav>

      <main class="studio-main">
        <div class="status-banner ${n.statusIsError?"error":""}" role="status" aria-live="polite">
          <span>${s(n.statusMessage)}</span>
          <button class="btn btn-sm" id="btn-refresh-all">Refresh</button>
        </div>
        ${i}
      </main>

      ${n.terminalOpen?`<section class="terminal-drawer" aria-label="Confined Witty Terminal Drawer">
              <div style="display:flex;justify-content:space-between;align-items:center;">
                <strong>Witty Terminal Drawer</strong>
                <span style="font-size:0.75rem;color:#94a3b8;">${s(n.terminalEngine)}</span>
              </div>
              <div class="terminal-log">${s(n.terminalLog.join(`
`))}</div>
              <form class="terminal-input-row" id="terminal-form">
                <input id="terminal-input" aria-label="Terminal command" placeholder="Type 'help', 'status', 'kernels', 'mcp-tools', or 'templates'..." />
                <button class="btn btn-sm btn-primary" type="submit">Send</button>
              </form>
            </section>`:""}
      ${kt()}
    </div>
  `,$t()}function $t(){var e,t,i,a,r,o,m,f,h,p,u,g,w,_,P,C,H,z,Q,K,X,Z,Y,ee;(e=document.getElementById("top-run-dirty"))==null||e.addEventListener("click",()=>void O(!0)),(t=document.getElementById("top-palette"))==null||t.addEventListener("click",()=>{var l;n.paletteOpen=!n.paletteOpen,n.paletteQuery="",k(),(l=document.getElementById("palette-input"))==null||l.focus()}),(i=document.getElementById("top-terminal"))==null||i.addEventListener("click",()=>{n.terminalOpen=!n.terminalOpen,k()}),(a=document.getElementById("btn-refresh-all"))==null||a.addEventListener("click",()=>void be()),(r=document.getElementById("theme-select"))==null||r.addEventListener("change",l=>{le(l.target.value)}),document.querySelectorAll("[data-switch-tab]").forEach(l=>{l.addEventListener("click",()=>{n.tab=l.dataset.switchTab,k()})}),document.querySelectorAll("[data-load-template]").forEach(l=>{l.addEventListener("click",()=>{const c=l.dataset.loadTemplate;c&&ce(c)})}),(o=document.getElementById("btn-pipe-add-node"))==null||o.addEventListener("click",()=>{var L,R,M,B;if(!n.pipeline)return;const l=((L=document.getElementById("pipe-node-id"))==null?void 0:L.value.trim())||`node_${n.pipeline.nodes.length+1}`,c=((R=document.getElementById("pipe-node-label"))==null?void 0:R.value.trim())||l,y=((M=document.getElementById("pipe-node-kernel"))==null?void 0:M.value)||"vsl.stats_summary",S=((B=document.getElementById("pipe-node-parent"))==null?void 0:B.value)||"",$=n.kernels.find(J=>J.id===y);n.pipeline.nodes.push({id:l,label:c,domain:($==null?void 0:$.domain)??"studio",kernel:y,x:60+n.pipeline.nodes.length*40,y:60,params:{},source:"",status:"dirty"}),S&&n.pipeline.edges.push({id:`e_${S}_${l}`,from_node:S,from_port:"out",to_node:l,to_port:"in"}),d(`Added pipeline node '${l}' (${y}).`)}),(m=document.getElementById("btn-pipe-run"))==null||m.addEventListener("click",()=>void de()),(f=document.getElementById("btn-pipe-run-top"))==null||f.addEventListener("click",()=>void de()),(h=document.getElementById("btn-pipe-to-nb"))==null||h.addEventListener("click",()=>void ut()),(p=document.getElementById("btn-pipe-sync-nb"))==null||p.addEventListener("click",async()=>{n.pipeline=await I(),d("Synced Visual Pipeline from active Reactive Notebook.")}),(u=document.getElementById("btn-run-dirty"))==null||u.addEventListener("click",()=>void O(!0)),(g=document.getElementById("btn-run-all"))==null||g.addEventListener("click",()=>void O(!1)),(w=document.getElementById("btn-add-cell"))==null||w.addEventListener("click",async()=>{var l,c,y,S,$;try{const L=((l=document.getElementById("cell-id"))==null?void 0:l.value.trim())||`cell_${Date.now()%1e4}`,R=((c=document.getElementById("cell-title"))==null?void 0:c.value.trim())||L,M=((y=document.getElementById("cell-kernel"))==null?void 0:y.value)||"vsl.stats_summary",B=((S=document.getElementById("cell-deps"))==null?void 0:S.value.trim())||"",J=(($=document.getElementById("cell-source"))==null?void 0:$.value)||"",ye=B?B.split(",").map(ge=>ge.trim()).filter(Boolean):[];n.notebook=await We({id:L,title:R,kind:"",kernel:M,depends_on:ye,params:{},source:J}),n.pipeline=await I(),d(`Added cell '${L}' (${M}). Click Run Dirty to execute.`)}catch(L){d(`Add cell failed: ${String(L)}`,!0)}}),document.querySelectorAll("[data-copy-cell]").forEach(l=>{l.addEventListener("click",async()=>{var $;const c=l.dataset.copyCell,y=($=n.notebook)==null?void 0:$.cells.find(L=>L.id===c);if(!y)return;const S=await se(y.output.svg||y.output.json_payload||y.output.text);d(S?`Copied output of '${c}' to clipboard.`:`Clipboard unavailable for '${c}'.`)})}),document.querySelectorAll("[data-mark-dirty]").forEach(l=>{l.addEventListener("click",async()=>{var S;const c=l.dataset.markDirty,y=(S=n.notebook)==null?void 0:S.cells.find($=>$.id===c);if(y)try{await qe(y.id,y.params,y.source),await O(!0)}catch($){d(`Re-evaluate failed: ${String($)}`,!0)}})}),(_=document.getElementById("btn-export-ipynb"))==null||_.addEventListener("click",async()=>{try{n.exportPreview=await Ke(),await se(n.exportPreview),d("Exported Jupyter .ipynb (nbformat v4.5) and copied to clipboard.")}catch(l){d(`Export .ipynb failed: ${String(l)}`,!0)}}),(P=document.getElementById("btn-export-static"))==null||P.addEventListener("click",async()=>{var l;try{const c=await ze(((l=n.notebook)==null?void 0:l.title)??"");n.exportPreview=c.html_fragment,d(`Exported zero-execution static HTML bundle (sha256: ${c.bundle_sha256.slice(0,12)}...).`)}catch(c){d(`Static export failed: ${String(c)}`,!0)}}),(C=document.getElementById("btn-export-pdf"))==null||C.addEventListener("click",async()=>{var l;try{await Qe(((l=n.notebook)==null?void 0:l.title)??"");const c=await je();d(c)}catch(c){d(`PDF export failed: ${String(c)}`,!0)}}),(H=document.getElementById("btn-save-ws"))==null||H.addEventListener("click",async()=>{var c;const l=((c=n.notebook)==null?void 0:c.id)??"studio-session";try{await st(l),n.workspaces=await me(),d(`Saved workspace '${l}' via Vulpi storage.`)}catch(y){d(`Save workspace failed: ${String(y)}`,!0)}}),document.querySelectorAll("[data-load-ws]").forEach(l=>{l.addEventListener("click",async()=>{const c=l.dataset.loadWs;if(c)try{n.notebook=await lt(c),n.pipeline=await I(),d(`Loaded workspace '${c}' (re-validated under SandboxPolicy).`)}catch(y){d(`Load workspace failed: ${String(y)}`,!0)}})}),(z=document.getElementById("btn-clear-exp"))==null||z.addEventListener("click",async()=>{await et(),n.experiments=await N(),d("Cleared Experiment Tracker runs.")}),(Q=document.getElementById("mcp-tool-select"))==null||Q.addEventListener("change",l=>{n.selectedMcpTool=l.target.value,k()}),(K=document.getElementById("mcp-tool-args"))==null||K.addEventListener("input",l=>{n.mcpArgsJson=l.target.value}),(X=document.getElementById("btn-mcp-run"))==null||X.addEventListener("click",()=>void mt()),document.querySelectorAll("[data-mcp-view]").forEach(l=>{l.addEventListener("click",()=>{const c=l.dataset.mcpView;c&&fe(c)})}),(Z=document.getElementById("terminal-form"))==null||Z.addEventListener("submit",l=>{l.preventDefault();const c=document.getElementById("terminal-input");c&&(bt(c.value),c.value="")}),(Y=document.getElementById("palette-backdrop"))==null||Y.addEventListener("click",l=>{l.target===l.currentTarget&&(n.paletteOpen=!1,k())}),(ee=document.getElementById("palette-input"))==null||ee.addEventListener("input",l=>{n.paletteQuery=l.target.value,k();const c=document.getElementById("palette-input");c&&(c.focus(),c.setSelectionRange(c.value.length,c.value.length))}),document.querySelectorAll("[data-palette-action]").forEach(l=>{l.addEventListener("click",()=>{const c=l.dataset.paletteAction??"";n.paletteOpen=!1,c.startsWith("tab:")?(n.tab=c.slice(4),k()):c==="run:dirty"?O(!0):c==="run:all"?O(!1):c==="toggle:terminal"?(n.terminalOpen=!n.terminalOpen,k()):c.startsWith("theme:")?le(c.slice(6)):c.startsWith("tpl:")&&ce(c.slice(4))})}),window.__studioImportIpynb=Xe}window.addEventListener("keydown",e=>{var t;(e.ctrlKey||e.metaKey)&&e.key.toLowerCase()==="k"?(e.preventDefault(),n.paletteOpen=!n.paletteOpen,n.paletteQuery="",k(),(t=document.getElementById("palette-input"))==null||t.focus()):e.key==="Escape"&&n.paletteOpen&&(n.paletteOpen=!1,k())});dt(e=>{n.notebook=e,k()});k();be();
