/* RESCATA · frontend. Toda la lógica y los datos viven en el backend (SQLite + triggers + procedimientos);
   esta página solo muestra el estado que devuelve /api/estado y llama a /api/accion. */
(function(){
'use strict';
var $=function(s,r){return (r||document).querySelector(s)},$$=function(s,r){return [].slice.call((r||document).querySelectorAll(s))};
var esc=function(s){return String(s==null?'':s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;')};
var fmt=function(n,d){return Number(n||0).toLocaleString('es-PE',{minimumFractionDigits:d||0,maximumFractionDigits:d||0})};
var NOW=new Date(),MID=new Date(NOW.getFullYear(),NOW.getMonth(),NOW.getDate()),FR=(NOW-MID)/864e5;
var fdate=function(off){return new Date(MID.getTime()+Math.floor(off)*864e5).toLocaleDateString('es-PE',{day:'2-digit',month:'2-digit',year:'numeric'})};
var D=null,S=null,M={},TR=[],role='org',who=null,view='',showTrace=true,cache={},CONS=null;
/* ---------- datos (vienen de la base) ---------- */
function G(t,id){if(!M[t]){M[t]={};S[t].forEach(function(r){M[t][r[0]]=r})}return M[t][id]}
function eP(p){return D.est_don[p[3]]}
function saldo(l){return l[10]}
function dias(l){return Math.round((l[5]-FR)*10)/10}
function urg(d){return d<=15?'CRITICA':d<=30?'ALTA':d<=60?'MEDIA':'NORMAL'}
function lotes(){return S.lineas.filter(function(l){return l[11]===1}).sort(function(a,b){return a[5]-b[5]||a[0]-b[0]})}
function valorP(p){return S.dparciales.reduce(function(a,d){return d[1]===p?a+d[3]*G('lineas',d[2])[9]:a},0)}
function pesoP(p){return S.dparciales.reduce(function(a,d){if(d[1]!==p)return a;var l=G('lineas',d[2]);return a+d[3]/l[6]*(l[8]||0)},0)}
function lineasP(p){return S.dparciales.filter(function(d){return d[1]===p})}
function donanteDe(l){var o=G('ofertas',l[1]);return G('donantes',o[1])}
function pill(e){var k=e.indexOf('CANCELADA')===0?'CANCELADA':(['PENDIENTE','ASIGNADA','ENTREGADA'].indexOf(e)>-1?e:'OTRO');return '<span class="pill p-'+k+'">'+esc(e)+'</span>'}
function upill(d){var u=urg(d);return '<span class="pill u-'+u+'">'+u+'</span>'}
/* ---------- comunicación con el backend ---------- */
function api(url,body){return fetch(url,body?{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)}:{}).then(function(r){return r.json()})}
function refresh(){return api('/api/estado').then(function(d){D=d;S=d;M={};TR=d.bitacora;return d})}
function act(body){body.rol=role;
  return api('/api/accion',body).then(function(r){if(r.error){toast('Error del servidor: '+r.error,true);return {ok:false}}
    return refresh().then(function(){paintTrace();if(!r.ok)toast(r.mensaje,true);return r})})}
var NAV={admin:[['panel','Panel'],['sol','Solicitudes'],['ofe','Ofertas'],['dir','Directorio'],['comp','Comprobantes'],['rep','Reportes'],['reg','Reglas de negocio'],['bit','Bitácora'],['scr','Scripts']],
 org:[['cat','Pedir donación'],['mis','Mis solicitudes'],['cta','Mi organización'],['scr','Scripts']],
 don:[['pub','Publicar oferta'],['mio','Mis ofertas'],['scr','Scripts']]};
var cart=[],qsel='C01',filt={sol:{g:'',q:''},cat:{q:'',u:'',c:true},ofe:{e:''},dir:{t:'org',q:''}},scur=1,codeState={lines:[],blk:[],hits:[],hi:-1};
function toast(m,bad){var d=document.createElement('div');d.textContent=m;if(bad)d.className='bad';$('#toast').appendChild(d);setTimeout(function(){d.remove()},bad?6500:3200)}
function head(t,p){return '<div class="head"><h2>'+t+'</h2><p>'+p+'</p></div>'}
function tbl(cols,rows,cls){return '<div class="tw"><table><thead><tr>'+cols.map(function(c){return '<th'+(c.charAt(0)==='#'?' class="n"':'')+'>'+esc(c.replace(/^#/,''))+'</th>'}).join('')+'</tr></thead><tbody>'+(rows.length?rows.join(''):'<tr><td colspan="'+cols.length+'" class="empty">Sin resultados</td></tr>')+'</tbody></table></div>'}
function opts(arr,sel){return arr.map(function(a){return '<option value="'+esc(a[0])+'"'+(String(a[0])===String(sel)?' selected':'')+'>'+esc(a[1])+'</option>'}).join('')}
function myOrg(){return who&&role==='org'?G('orgs',who):null}
function myDon(){return who&&role==='don'?G('donantes',who):null}
function grupo(e){return e==='PENDIENTE'||e==='ASIGNADA'||e==='ENTREGADA'?e:e.indexOf('CANCELADA')===0?'CANCELADA':'OTRO'}
/* --- panel --- */
function vPanel(){
  var L=lotes(),by={CRITICA:[0,0],ALTA:[0,0],MEDIA:[0,0],NORMAL:[0,0]},val=0;
  L.forEach(function(l){var v=saldo(l)*l[9],u=urg(dias(l));by[u][0]++;by[u][1]+=v;val+=v});
  var g={PENDIENTE:0,ASIGNADA:0,ENTREGADA:0,CANCELADA:0,OTRO:0};S.parciales.forEach(function(p){g[grupo(eP(p))]++});
  var comp=S.comprobantes.reduce(function(a,c){return a+c[5]},0),mx=Math.max.apply(null,Object.keys(by).map(function(k){return by[k][0]}))||1,mg=Math.max.apply(null,Object.keys(g).map(function(k){return g[k]}))||1;
  var crit=L.slice(0,8).map(function(l){var d=donanteDe(l);return '<tr><td>'+esc(G('alimentos',l[2])[1])+'</td><td>'+esc(d[1])+'</td><td class="n">'+fmt(saldo(l))+'</td><td class="n">'+dias(l)+'</td><td>'+upill(dias(l))+'</td></tr>'});
  return head('Panel del administrador','Resumen en vivo calculado con las vistas del script 4: v_lotes_disponibles y v_saldo_linea. Cambia cuando una organización pide o un donante publica.')+
  '<div class="kpis"><div class="kpi"><b>'+fmt(L.length)+'</b><span>líneas disponibles</span></div><div class="kpi"><b>S/ '+fmt(val)+'</b><span>stock vigente</span></div><div class="kpi"><b>'+fmt(g.PENDIENTE)+'</b><span>solicitudes pendientes</span></div><div class="kpi"><b>'+fmt(g.ENTREGADA)+'</b><span>entregadas</span></div><div class="kpi"><b>S/ '+fmt(comp)+'</b><span>comprobantes emitidos</span></div></div>'+
  '<div class="two"><div class="card"><h3>Stock por urgencia (consulta C08)</h3>'+Object.keys(by).map(function(k){return '<div class="row" style="margin:6px 0;flex-wrap:nowrap;align-items:center"><span class="pill u-'+k+'" style="width:76px;text-align:center">'+k+'</span><div style="flex:1"><div class="bar" style="width:'+Math.max(2,by[k][0]/mx*100)+'%"></div></div><span class="mono" style="width:150px;text-align:right">'+by[k][0]+' líneas · S/ '+fmt(by[k][1])+'</span></div>'}).join('')+'</div>'+
  '<div class="card"><h3>Solicitudes por estado</h3>'+Object.keys(g).map(function(k){return '<div class="row" style="margin:6px 0;flex-wrap:nowrap;align-items:center"><span style="width:96px">'+pill(k==='OTRO'?'OTROS':k).replace('p-OTRO','p-OTRO')+'</span><div style="flex:1"><div class="bar" style="width:'+Math.max(2,g[k]/mg*100)+'%"></div></div><span class="mono" style="width:40px;text-align:right">'+g[k]+'</span></div>'}).join('')+'</div></div>'+
  '<div class="card"><h3>Lo que vence primero (consulta C07)</h3>'+tbl(['Alimento','Donante','#Saldo','#Días','Urgencia'],crit)+'</div>'}
/* --- solicitudes --- */
function solRows(list){return list.map(function(p){var o=G('orgs',p[1]);return '<tr class="clk" data-a="sol" data-x="'+p[0]+'"><td>#'+p[0]+'</td><td>'+fdate(p[2])+'</td><td>'+esc(o[1])+'</td><td>'+pill(eP(p))+'</td><td class="n">'+lineasP(p[0]).length+'</td><td class="n">S/ '+fmt(valorP(p[0]),2)+'</td></tr>'})}
function vSol(){var f=filt.sol,list=S.parciales.slice().sort(function(a,b){return b[0]-a[0]}).filter(function(p){return(!f.g||grupo(eP(p))===f.g)&&(!f.q||G('orgs',p[1])[1].toLowerCase().indexOf(f.q.toLowerCase())>-1)});
  return head('Solicitudes','Tabla donacion_parcial. Abre una solicitud para cambiarle el estado, programar el recojo o emitir el comprobante: cada acción llama a un procedimiento del script 8.')+
  '<div class="card"><div class="row"><div class="fld"><label for="fg">Estado</label><select id="fg"><option value="">Todos</option>'+opts([['PENDIENTE','PENDIENTE'],['ASIGNADA','ASIGNADA'],['ENTREGADA','ENTREGADA'],['CANCELADA','CANCELADA']],f.g)+'</select></div><div class="fld"><label for="fq">Organización</label><input id="fq" type="search" value="'+esc(f.q)+'" placeholder="Buscar"></div><span class="sub">'+list.length+' solicitudes, se muestran '+Math.min(40,list.length)+'</span></div></div>'+
  '<div class="card">'+tbl(['Solicitud','Fecha','Organización','Estado','#Líneas','#Valor'],solRows(list.slice(0,40)))+'</div>'}
function opcionesEstado(){var o=[['PENDIENTE','PENDIENTE'],['ASIGNADA','ASIGNADA'],['ENTREGADA','ENTREGADA']];Object.keys(D.est_don).forEach(function(k){if(D.est_don[k].indexOf('CANCELADA')===0)o.push([D.est_don[k],D.est_don[k]])});return o}
function solModal(pid){
  var p=G('parciales',pid),o=G('orgs',p[1]),e=eP(p),ls=lineasP(pid),des=S.despachos.filter(function(d){return d[1]===pid}),cp=S.comprobantes.filter(function(c){return c[1]===pid})[0];
  var rows=ls.map(function(d){var l=G('lineas',d[2]);return '<tr><td>'+l[0]+'</td><td>'+esc(G('alimentos',l[2])[1])+'</td><td>'+esc(donanteDe(l)[1])+'</td><td>'+fdate(l[5])+'</td><td class="n">'+d[3]+'</td><td class="n">'+fmt(d[3]*l[9],2)+'</td></tr>'});
  var hist=D.hist.filter(function(h){return h[1]===pid}).map(function(h){return '<tr><td>'+(h[2]?esc(D.est_don[h[2]]):'NULL')+'</td><td>'+esc(D.est_don[h[3]])+'</td><td>'+h[4]+'</td></tr>'});
  var h='<div class="mh"><div><h3>Solicitud #'+pid+'</h3><div class="sub">'+esc(o[1])+' · '+fdate(p[2])+'</div></div><div>'+pill(e)+' <button class="btn alt sm" data-a="cerrar" type="button">Cerrar</button></div></div>'+
  '<div class="kpis"><div class="kpi"><b>S/ '+fmt(valorP(pid),2)+'</b><span>fn_valor_solicitud</span></div><div class="kpi"><b>'+fmt(pesoP(pid),2)+' kg</b><span>fn_peso_solicitud</span></div><div class="kpi"><b>'+ls.length+'</b><span>líneas</span></div></div>'+
  '<h4>Líneas asignadas</h4>'+tbl(['Línea','Alimento','Donante','Vence','#Cantidad','#Valor S/'],rows)+
  (hist.length?'<h4 style="margin-top:12px">historial_estado_donacion (RN-18)</h4>'+tbl(['Anterior','Nuevo','Hora'],hist):'')+
  '<h4 style="margin:12px 0 4px">Despacho y comprobante</h4>';
  h+=des.length?des.map(function(d){var v=G('vehiculos',d[2]),r=S.desresp.filter(function(x){return x[1]===d[0]}).map(function(x){var q=G('personas',x[2]);return q[2]+' '+q[3]}).join(', ');return '<div class="sub">Despacho #'+d[0]+' · '+fdate(d[3])+' · vehículo '+esc(v[1])+' ('+(v[4]||'s/d')+' kg) · recoge '+esc(r)+'</div>'}).join(''):'<div class="sub">Sin despacho programado.</div>';
  h+=cp?'<div class="sub">Comprobante '+esc(cp[2])+'-'+String(cp[3]).padStart(8,'0')+' por S/ '+fmt(cp[5],2)+'</div>':'<div class="sub">Sin comprobante.</div>';
  var acts='';
  if(role==='admin'){acts+='<div class="row"><div class="fld"><label for="mest">Nuevo estado</label><select id="mest">'+opts(opcionesEstado(),e)+'</select></div><button class="btn" data-a="estado" data-x="'+pid+'" type="button">Cambiar estado</button></div>'}
  if(role==='org'&&e==='PENDIENTE'){acts+='<button class="btn warn" data-a="cancel" data-x="'+pid+'" type="button">Cancelar solicitud</button>'}
  if((role==='admin'||role==='org')&&!des.length){
    var vs=S.vehiculos.filter(function(v){return v[5]==null||v[5]===p[1]}).slice(0,60),ps=S.personas.filter(function(x){return x[1]===p[1]});
    var vopts=opts(vs.map(function(v){return [v[0],v[1]+' · '+(v[4]||'s/d')+' kg'+(v[5]==null?' (banco)':' (propio)')]})),popts=opts(ps.map(function(x){return [x[0],x[2]+' '+x[3]]}));
    var todos=S.vehiculos.filter(function(v){return v[5]!=null&&v[5]!==p[1]}).slice(0,1);
    acts+='<div class="card" style="margin-top:10px"><h3>Programar recojo</h3><div class="row"><div class="fld"><label for="dv">Vehículo</label><select id="dv">'+vopts+(todos.length?'<option value="'+todos[0][0]+'">'+esc(todos[0][1])+' · de otra organización (probar RN-13)</option>':'')+'</select></div><div class="fld"><label for="dp">Responsable</label><select id="dp">'+popts+'</select></div><div class="fld"><label for="df">Fecha</label><input id="df" type="date" value="'+isoDate(0)+'"></div><button class="btn" data-a="desp" data-x="'+pid+'" type="button">Registrar despacho</button></div></div>'}
  if(role==='admin'&&!cp){acts+='<div class="card" style="margin-top:10px"><h3>Comprobante</h3><div class="row"><div class="fld"><label for="cs">Serie</label><input id="cs" value="F001" size="6"></div><button class="btn" data-a="comp" data-x="'+pid+'" type="button">Emitir comprobante</button><span class="sub">Solo si la solicitud está ENTREGADA (RN-16).</span></div></div>'}
  openModal(h+acts)}
function isoDate(off){var d=new Date(MID.getTime()+off*864e5);return d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0')+'-'+String(d.getDate()).padStart(2,'0')}
function offOf(iso){var a=iso.split('-');return Math.round((new Date(+a[0],+a[1]-1,+a[2])-MID)/864e5)}
/* --- ofertas --- */
function vOfe(){var f=filt.ofe,list=S.ofertas.slice().sort(function(a,b){return b[0]-a[0]}).filter(function(o){return!f.e||D.est_ofe[o[2]]===f.e}).slice(0,40);
  var rows=list.map(function(o){var ls=S.lineas.filter(function(l){return l[1]===o[0]}),mn=ls.length?Math.min.apply(null,ls.map(dias)):null,sal=ls.reduce(function(a,l){return a+saldo(l)},0);
    return '<tr><td>#'+o[0]+'</td><td>'+esc(G('donantes',o[1])[1])+'</td><td>'+pill(D.est_ofe[o[2]])+'</td><td>'+ls.map(function(l){return esc(G('alimentos',l[2])[1])}).join(', ')+'</td><td class="n">'+(mn==null?'-':mn)+'</td><td class="n">'+fmt(sal)+'</td></tr>'});
  return head('Ofertas de donantes','Tabla donacion_ofrecida con sus líneas. El botón ejecuta sp_cerrar_ofertas_vencidas (script 9), un cursor FOR UPDATE.')+
  '<div class="card"><div class="row"><div class="fld"><label for="fe">Estado</label><select id="fe"><option value="">Todos</option>'+opts([['PUBLICADA','PUBLICADA'],['ASIGNADO','ASIGNADO'],['CERRADO','CERRADO']],f.e)+'</select></div><button class="btn" data-a="cerrarv" type="button">Cerrar ofertas vencidas</button></div></div><div class="card">'+tbl(['Oferta','Donante','Estado','Alimentos','#Días mín.','#Saldo'],rows)+'</div>'}
/* --- directorio --- */
function vDir(){var f=filt.dir,isO=f.t==='org',src=isO?S.orgs:S.donantes,q=f.q.toLowerCase();
  var list=src.filter(function(r){return!q||r[1].toLowerCase().indexOf(q)>-1}).slice(0,40);
  var rows=list.map(function(r){var est=isO?D.est_org[r[2]]:D.est_dnt[r[3]],ok=est==='ACTIVA'||est==='ACTIVO';
    return '<tr><td>#'+r[0]+'</td><td>'+esc(r[1])+'</td><td><span class="pill '+(ok?'p-OK':'p-BAD')+'">'+esc(est)+'</span></td><td>'+(isO?(r[4]?'con refrigeración':'sin refrigeración'):esc(r[2]||''))+'</td><td><button class="btn alt sm" data-a="tog" data-x="'+r[0]+'" type="button">'+(ok?'Suspender':'Activar')+'</button></td></tr>'});
  return head('Directorio','Suspende una organización y prueba pedir con ella: el trigger RN-07 la rechaza. Suspende un donante y prueba publicar: RN-05.')+
  '<div class="card"><div class="row"><div class="pills" style="margin:0"><button type="button" data-a="dt" data-x="org" aria-pressed="'+isO+'">Organizaciones</button><button type="button" data-a="dt" data-x="don" aria-pressed="'+!isO+'">Donantes</button></div><div class="fld"><label for="dq">Buscar</label><input id="dq" type="search" value="'+esc(f.q)+'"></div></div></div><div class="card">'+tbl(['Id','Nombre','Estado',isO?'Refrigeración':'RUC',''],rows)+'</div>'}
/* --- comprobantes --- */
function vComp(){var rows=S.comprobantes.slice().sort(function(a,b){return b[0]-a[0]}).slice(0,40).map(function(c){var p=G('parciales',c[1]),o=G('orgs',p[1]),ls=lineasP(c[1]),d=ls.length?donanteDe(G('lineas',ls[0][2]))[1]:'-',rec=Math.round(valorP(c[1])*100)/100,ok=Math.abs(rec-c[5])<0.005;
  return '<tr><td>'+esc(c[2])+'-'+String(c[3]).padStart(8,'0')+'</td><td>'+esc(d)+'</td><td>'+esc(o[1])+'</td><td class="n">'+fmt(c[5],2)+'</td><td class="n">'+fmt(rec,2)+'</td><td><span class="pill '+(ok?'p-OK':'p-BAD')+'">'+(ok?'Coincide':'Difiere')+'</span></td></tr>'});
  return head('Comprobantes','Vista v_comprobante_valorizado: monto emitido contra monto recalculado (consulta C09).')+'<div class="card">'+tbl(['Comprobante','Donante','Receptora','#Emitido S/','#Recalculado S/','Control'],rows)+'</div>'}
/* --- reportes --- */
function vRep(){if(!CONS){api('/api/consultas').then(function(c){CONS=c;if(view==='rep')render(true)});return head('Reportes del script 5','Ejecutando las consultas en la base...')}
  var q=CONS[qsel];return head('Reportes del script 5','Las 10 consultas JOIN de 5.ConsultasJoin.sql, ejecutadas ahora mismo sobre la base.')+
  '<div class="card"><div class="pills">'+Object.keys(CONS).map(function(k){return '<button type="button" data-a="q" data-x="'+k+'" aria-pressed="'+(k===qsel)+'">'+k+'</button>'}).join('')+'</div><p class="sub"><b>'+qsel+'</b> '+esc(q.titulo)+'. '+fmt(q.total)+' filas'+(q.total>q.rows.length?', se muestran '+q.rows.length:'')+'.</p>'+
  tbl(q.cols.map(function(c,i){return (q.rows.length&&typeof q.rows[0][i]==='number'?'#':'')+c}),q.rows.map(function(r){return '<tr>'+r.map(function(v){return '<td'+(typeof v==='number'?' class="n"':'')+'>'+(v===null?'NULL':typeof v==='number'?fmt(v,Number.isInteger(v)?0:2):esc(v))+'</td>'}).join('')+'</tr>'}))+'</div>'}
/* --- reglas --- */
function vReg(){var rows=D.ref_rn.map(function(r){var c=D.rn[r.id]||{ok:0,err:0};return '<tr><td><b>'+r.id+'</b></td><td style="min-width:260px">'+esc(r.texto)+'</td><td>'+r.tipo+'</td><td>'+(r.codigo?'ORA'+r.codigo:'-')+'</td><td class="n">'+c.ok+'</td><td class="n">'+c.err+'</td></tr>'});
  return head('Reglas de negocio','Script 3. Los contadores vienen de la tabla rn_stats: suben con cada trigger que se dispara y con cada rechazo.')+'<div class="card">'+tbl(['Regla','Qué exige','Mecanismo','Error','#Cumplidas','#Rechazos'],rows)+'</div>'}
/* --- bitácora --- */
function vBit(){var rows=TR.map(function(t){return '<tr><td class="mono">'+t.ts.slice(11,19)+'</td><td>'+t.rol+'</td><td>'+esc(t.title)+'</td><td>'+t.steps.length+' pasos</td><td><span class="pill '+(t.ok?'p-OK':'p-BAD')+'">'+(t.ok?'COMMIT':'ROLLBACK')+'</span></td><td class="sub">'+esc(t.msg||'')+'</td></tr>'});
  var hs=D.hist.slice().reverse().map(function(h){return '<tr><td>#'+h[1]+'</td><td>'+(h[2]?esc(D.est_don[h[2]]):'NULL')+'</td><td>'+esc(D.est_don[h[3]])+'</td><td class="mono">'+h[4]+'</td></tr>'});
  return head('Bitácora de la sesión','Tabla bitacora: cada acción confirmada o deshecha, y las filas que RN-18 escribió en historial_estado_donacion.')+'<div class="card"><h3>Acciones</h3>'+tbl(['Hora','Rol','Acción','Pasos','Resultado','Detalle'],rows)+'</div><div class="card"><h3>historial_estado_donacion</h3>'+tbl(['Solicitud','Estado anterior','Estado nuevo','Hora'],hs)+'</div>'}
/* --- organización --- */
function vCat(){
  var o=myOrg(),est=D.est_org[o[2]],L=lotes(),f=filt.cat,q=f.q.toLowerCase();
  var tot={};L.forEach(function(l){tot[l[2]]=(tot[l[2]]||0)+saldo(l)});
  var aliOpts=Object.keys(tot).map(function(k){var a=G('alimentos',+k);return [k,a[1]+' · saldo '+fmt(tot[k])+(a[3]?' · refrigerado':'')]}).sort(function(a,b){return a[1]<b[1]?-1:1});
  var list=L.filter(function(l){var a=G('alimentos',l[2]);return(!q||a[1].toLowerCase().indexOf(q)>-1||donanteDe(l)[1].toLowerCase().indexOf(q)>-1)&&(!f.u||urg(dias(l))===f.u)&&(!f.c||a[3]===0||o[4]===1)});
  var rows=list.slice(0,40).map(function(l){var a=G('alimentos',l[2]);return '<tr><td>'+esc(a[1])+(a[3]?' <span class="pill p-ASIGNADA">frío</span>':'')+'</td><td>'+esc(donanteDe(l)[1])+'</td><td class="n">'+fmt(saldo(l))+'</td><td class="n">S/ '+fmt(l[9],2)+'</td><td>'+dias(l)+' d '+upill(dias(l))+'</td><td><input type="number" min="1" value="1" id="q'+l[0]+'" aria-label="Cantidad línea '+l[0]+'"> <button class="btn sm" data-a="add" data-x="'+l[0]+'" type="button">Agregar</button></td></tr>'});
  var cartRows=cart.map(function(c,i){var l=G('lineas',c.l);return '<div class="row" style="justify-content:space-between;flex-wrap:nowrap;margin:4px 0"><span>'+esc(G('alimentos',l[2])[1])+' <span class="mono">x '+c.c+'</span></span><button class="btn alt sm" data-a="del" data-x="'+i+'" type="button">Quitar</button></div>'}).join('');
  var vc=cart.reduce(function(a,c){return a+c.c*G('lineas',c.l)[9]},0);
  return head('Pedir una donación','Entras como '+esc(o[1])+'. Pide por lote (sp_asignar_linea) o por alimento (sp_asignar_automatico, que reparte entre los lotes que vencen primero). Mira a la derecha qué se ejecuta.')+
  (est!=='ACTIVA'?'<div class="note">Esta organización está en estado '+esc(est)+'. El trigger RN-07 va a rechazar cualquier solicitud nueva.</div>':'')+
  (o[4]===0?'<div class="note">Esta organización no tiene refrigeración. Los alimentos de frío se ocultan; desmarca el filtro para probar que RN-10 los rechaza.</div>':'')+
  '<div class="card"><h3>Pedido automático</h3><div class="row"><div class="fld"><label for="aa">Alimento</label><select id="aa">'+opts(aliOpts)+'</select></div><div class="fld"><label for="ac">Cantidad</label><input id="ac" type="number" min="1" value="10"></div><button class="btn" data-a="auto" type="button">Pedir con sp_asignar_automatico</button></div></div>'+
  '<div class="two" style="grid-template-columns:minmax(0,2fr) minmax(0,1fr)"><div class="card"><h3>Lotes disponibles (v_lotes_disponibles)</h3><div class="row" style="margin-bottom:8px"><div class="fld"><label for="cq">Buscar</label><input id="cq" type="search" value="'+esc(f.q)+'"></div><div class="fld"><label for="cu">Urgencia</label><select id="cu"><option value="">Todas</option>'+opts([['CRITICA','CRITICA'],['ALTA','ALTA'],['MEDIA','MEDIA'],['NORMAL','NORMAL']],f.u)+'</select></div><label class="sub" style="display:flex;gap:6px;align-items:center"><input type="checkbox" id="cc"'+(f.c?' checked':'')+'> solo compatibles</label></div><p class="sub">'+list.length+' líneas, se muestran '+Math.min(40,list.length)+'.</p>'+tbl(['Alimento','Donante','#Saldo','#Costo','Vence','Cantidad'],rows)+'</div>'+
  '<div class="card" style="align-self:start"><h3>Mi pedido</h3>'+(cartRows||'<p class="sub">Agrega lotes del catálogo.</p>')+'<p class="mono">Valor estimado: S/ '+fmt(vc,2)+'</p><button class="btn" data-a="enviar" type="button"'+(cart.length?'':' disabled')+'>Enviar solicitud</button></div></div>'}
function vMis(){var o=myOrg(),list=S.parciales.filter(function(p){return p[1]===o[0]}).sort(function(a,b){return b[0]-a[0]}).slice(0,30);
  return head('Mis solicitudes','Solicitudes de '+esc(o[1])+'. Abre una para programar el recojo (sp_registrar_despacho) o ver su comprobante. El administrador es quien pasa la solicitud a ASIGNADA y ENTREGADA.')+
  '<div class="card">'+tbl(['Solicitud','Fecha','Organización','Estado','#Líneas','#Valor'],solRows(list))+'</div>'}
function vCta(){var o=myOrg(),vs=S.vehiculos.filter(function(v){return v[5]===o[0]}),ps=S.personas.filter(function(p){return p[1]===o[0]});
  return head('Mi organización','Datos de organizacion, vehiculo y persona_recojo que usan las reglas RN-07, RN-10, RN-12 y RN-13.')+
  '<div class="kpis"><div class="kpi"><b>'+esc(D.est_org[o[2]])+'</b><span>estado</span></div><div class="kpi"><b>'+(o[4]?'Sí':'No')+'</b><span>tiene refrigeración</span></div><div class="kpi"><b>'+esc(D.tipo_org[o[3]]||'')+'</b><span>tipo</span></div></div><div class="card"><p>'+esc(o[1])+' · '+esc(o[5]||'')+'</p></div>'+
  '<div class="two"><div class="card"><h3>Vehículos propios</h3>'+tbl(['Placa','Marca','#Capacidad kg'],vs.map(function(v){return '<tr><td>'+esc(v[1])+'</td><td>'+esc(v[2])+'</td><td class="n">'+(v[4]||'s/d')+'</td></tr>'}))+'</div><div class="card"><h3>Personas de recojo</h3>'+tbl(['Nombre'],ps.map(function(p){return '<tr><td>'+esc(p[2]+' '+p[3])+'</td></tr>'}))+'</div></div>'}
/* --- donante --- */
function vPub(){var d=myDon(),est=D.est_dnt[d[3]];
  return head('Publicar una oferta','Entras como '+esc(d[1])+'. Publicar inserta en donacion_ofrecida y detalle_donacion_ofrecida; los triggers RN-05 y RN-06 validan al donante y la fecha de vencimiento.')+
  (est!=='ACTIVO'?'<div class="note">Este donante está en estado '+esc(est)+'. El trigger RN-05 va a rechazar la publicación.</div>':'')+
  '<div class="card"><div class="row"><div class="fld"><label for="pa">Alimento</label><select id="pa">'+opts(S.alimentos.slice().sort(function(a,b){return a[1]<b[1]?-1:1}).map(function(a){return [a[0],a[1]+(a[3]?' (frío)':'')]}))+'</select></div><div class="fld"><label for="pm">Marca</label><input id="pm" value="Marca demo"></div><div class="fld"><label for="pl">Código de lote</label><input id="pl" value="L-'+String(S.lineas.length+1).padStart(4,'0')+'"></div></div>'+
  '<div class="row" style="margin-top:8px"><div class="fld"><label for="pc">Cantidad</label><input id="pc" type="number" value="100"></div><div class="fld"><label for="pu">Unidad</label><select id="pu">'+opts(Object.keys(D.um).map(function(k){return [k,D.um[k]]}).slice(0,12))+'</select></div><div class="fld"><label for="pp">Peso total kg</label><input id="pp" type="number" value="50"></div><div class="fld"><label for="pk">Costo unitario S/</label><input id="pk" type="number" step="0.01" value="2.5"></div><div class="fld"><label for="pv">Vence</label><input id="pv" type="date" value="'+isoDate(45)+'"></div></div>'+
  '<div class="row" style="margin-top:8px"><div class="fld" style="flex:1"><label for="pd">Dirección de recojo</label><input id="pd" value="Av. Principal 123"></div><button class="btn" data-a="pub" type="button">Publicar oferta</button></div></div>'}
function vMio(){var d=myDon(),list=S.ofertas.filter(function(o){return o[1]===d[0]}).sort(function(a,b){return b[0]-a[0]}).slice(0,30);
  var ent=S.dparciales.reduce(function(a,x){var p=G('parciales',x[1]);if(eP(p)!=='ENTREGADA')return a;var l=G('lineas',x[2]),o=G('ofertas',l[1]);return o[1]===d[0]?a+x[3]*l[9]:a},0);
  var rows=[];list.forEach(function(o){S.lineas.filter(function(l){return l[1]===o[0]}).forEach(function(l){rows.push('<tr><td>#'+o[0]+'</td><td>'+esc(G('alimentos',l[2])[1])+'</td><td>'+pill(D.est_ofe[o[2]])+'</td><td>'+fdate(l[5])+' '+upill(dias(l))+'</td><td class="n">'+fmt(l[6])+'</td><td class="n">'+fmt(saldo(l))+'</td></tr>')})});
  return head('Mis ofertas','Lo que '+esc(d[1])+' tiene publicado y cuánto queda por repartir (v_saldo_linea).')+'<div class="kpis"><div class="kpi"><b>S/ '+fmt(ent,2)+'</b><span>entregado (fn_total_donado)</span></div><div class="kpi"><b>'+list.length+'</b><span>ofertas publicadas</span></div></div><div class="card">'+tbl(['Oferta','Alimento','Estado','Vence','#Publicado','#Saldo'],rows)+'</div>'}
/* --- scripts --- */
var FILES=['1.CreaTablas.sql','2.LlenaTablas.sql','3.PoneReglas.sql','4.CreaVistas.sql','5.ConsultasJoin.sql','6.PlsqlBloques.sql','7.Funciones.sql','8.Procedimientos.sql','9.Cursores.sql','10.PruebasPlsql.sql'];
var WHAT=['Crea las 22 tablas, llaves y secuencias.','Carga los datos de prueba y reinicia las secuencias.','Reglas RN-01 a RN-18: CHECK y triggers.','Vistas que usan los reportes y el PL/SQL.','Las 10 consultas JOIN.','Bloques anónimos PL/SQL (ampliación).','Funciones almacenadas (ampliación).','Procedimientos almacenados (ampliación).','Cursores (ampliación).','Pruebas de procedimientos (ampliación).'];
function vScr(){return head('Scripts de la base','Código exacto de cada script. Las acciones de esta aplicación ejecutan lo que ves aquí: pedir llama al script 8, las reglas vienen del 3 y el saldo del 4 y el 7.')+
  '<div class="card"><div class="pills">'+FILES.map(function(f,i){return '<button type="button" data-a="scr" data-x="'+(i+1)+'" aria-pressed="'+((i+1)===scur)+'">'+f.split('.')[0]+'</button>'}).join('')+'</div><p class="sub" id="scrwhat"></p>'+
  '<div class="codebox"><div class="ctools"><span id="fname"></span><input id="q" type="search" placeholder="Buscar en el script" aria-label="Buscar en el script"><button id="qprev" type="button">Anterior</button><button id="qnext" type="button">Siguiente</button><span id="qinfo"></span><button id="copy" type="button">Copiar script</button></div><div class="code" id="code" tabindex="0" aria-label="Código del script"><div class="sizer" id="sizer"><div class="rows" id="rows"></div></div></div></div></div>'}
var KW=/^(?:SELECT|FROM|WHERE|AND|OR|NOT|IN|IS|NULL|AS|ON|JOIN|INNER|LEFT|RIGHT|CROSS|OUTER|GROUP|BY|ORDER|HAVING|INSERT|INTO|VALUES|UPDATE|SET|DELETE|CREATE|OR|REPLACE|ALTER|TABLE|ADD|CONSTRAINT|PRIMARY|KEY|FOREIGN|REFERENCES|UNIQUE|CHECK|DEFAULT|SEQUENCE|START|WITH|RESTART|INCREMENT|VIEW|INDEX|TRIGGER|BEFORE|AFTER|FOR|EACH|ROW|BEGIN|END|DECLARE|IF|THEN|ELSE|ELSIF|LOOP|WHILE|EXIT|WHEN|CASE|RETURN|RETURNS|FUNCTION|PROCEDURE|CURSOR|OPEN|FETCH|CLOSE|EXCEPTION|RAISE|RAISE_APPLICATION_ERROR|COMMIT|ROLLBACK|SAVEPOINT|TO|OF|DISTINCT|LIKE|EXISTS|BETWEEN|UNION|ALL|DESC|ASC|COMPOUND|IDENTITY|GENERATED|COUNT|SUM|MAX|MIN|AVG|ROUND|NVL|DECODE|RANK|OVER|ROWNUM|SYSDATE|SYSTIMESTAMP|TRUNC|LPAD|RPAD|SET|SHOW|ERRORS|SERVEROUTPUT|ON|VARIABLE|PRINT|OUT|NUMBER|VARCHAR2|VARCHAR|DATE|TIMESTAMP|TYPE|ROWTYPE|PRAGMA|EXCEPTION_INIT|CONSTANT|LOGGING|USING|DUAL|UNLIMITED|SIZE|FEEDBACK|DEFINE|LEAST|NO_DATA_FOUND|TOO_MANY_ROWS|DUP_VAL_ON_INDEX|OTHERS|SQLCODE|SQLERRM|DBMS_OUTPUT|PUT_LINE)$/i;
var TOK=/(--.*$)|('(?:[^']|'')*')|(\b\d+(?:\.\d+)?\b)|([A-Za-z_][\w$]*)/g;
function hl(line,inB){
  if(inB){var e=line.indexOf('*/');if(e<0)return '<span class="c">'+esc(line)+'</span>';return '<span class="c">'+esc(line.slice(0,e+2))+'</span>'+hl(line.slice(e+2),false)}
  var b=line.indexOf('/*');
  if(b>=0&&line.slice(0,b).indexOf("'")<0){return hl(line.slice(0,b),false)+(line.indexOf('*/',b)<0?'<span class="c">'+esc(line.slice(b))+'</span>':'<span class="c">'+esc(line.slice(b,line.indexOf('*/',b)+2))+'</span>'+hl(line.slice(line.indexOf('*/',b)+2),false))}
  var o='',last=0,m;TOK.lastIndex=0;
  while((m=TOK.exec(line))){o+=esc(line.slice(last,m.index));var t=m[0];
    if(m[1])o+='<span class="c">'+esc(t)+'</span>';else if(m[2])o+='<span class="s">'+esc(t)+'</span>';else if(m[3])o+='<span class="n">'+esc(t)+'</span>';
    else if(KW.test(t))o+='<span class="k">'+esc(t)+'</span>';else if(/^(fn_|sp_|seq_|trg_|v_)/i.test(t))o+='<span class="f">'+esc(t)+'</span>';else o+=esc(t);
    last=m.index+t.length}
  return o+esc(line.slice(last));
}
function renderRows(){
  var box=$('#code'),L=codeState.lines;if(!L.length)return;
  var s=Math.max(0,Math.floor(box.scrollTop/LH)-15),e=Math.min(L.length,s+Math.ceil(box.clientHeight/LH)+30),h='';
  for(var i=s;i<e;i++)h+='<div class="ln'+(codeState.hits.indexOf(i)>-1&&i===codeState.hits[codeState.hi]?' hit':'')+'"><i>'+(i+1)+'</i><span>'+hl(L[i],codeState.blk[i])+'</span></div>';
  $('#rows').style.transform='translateY('+(s*LH)+'px)';$('#rows').innerHTML=h;
}
function loadCode(n){
  $('#fname').textContent=FILES[n-1];codeState={lines:[],blk:[],hits:[],hi:-1};$('#rows').innerHTML='<div class="ln"><i></i><span>Cargando...</span></div>';$('#qinfo').textContent='';
  fetch('/api/script/'+n).then(function(r){if(!r.ok)throw 0;return r.text()}).then(function(t){
    if(scur!==n)return;var L=t.replace(/\r/g,'').replace(/\f/g,'').split('\n'),b=[],inB=false,mx=0;
    for(var i=0;i<L.length;i++){b.push(inB);var l=L[i];if(l.length>mx)mx=l.length;var p=l.lastIndexOf('/*'),q=l.lastIndexOf('*/');if(!inB&&p>=0&&q<p)inB=true;else if(inB&&q>=0&&(p<0||q>p))inB=false}
    codeState={lines:L,blk:b,hits:[],hi:-1,text:t};
    $('#sizer').style.height=(L.length*LH)+'px';$('#sizer').style.minWidth=(mx*7.8+90)+'px';$('#code').scrollTop=0;renderRows();
    $('#qinfo').textContent=L.length+' líneas';
  }).catch(function(){$('#rows').innerHTML='<div class="ln"><i></i><span>No se pudo cargar el archivo.</span></div>'});
}
function search(dir){
  var q=$('#q').value.toLowerCase(),c=codeState;if(!q){c.hits=[];c.hi=-1;$('#qinfo').textContent=c.lines.length+' líneas';renderRows();return}
  if(!c.hits.length||c.q!==q){c.hits=[];for(var i=0;i<c.lines.length;i++)if(c.lines[i].toLowerCase().indexOf(q)>-1)c.hits.push(i);c.q=q;c.hi=-1}
  if(!c.hits.length){$('#qinfo').textContent='Sin resultados';renderRows();return}
  c.hi=(c.hi+dir+c.hits.length)%c.hits.length;$('#qinfo').textContent=(c.hi+1)+' de '+c.hits.length;
  $('#code').scrollTop=Math.max(0,c.hits[c.hi]*LH-LH*4);renderRows();
}
var LH=20;
/* --- código de objetos (modal) --- */
function getScript(n){return cache[n]?Promise.resolve(cache[n]):fetch('/api/script/'+n).then(function(r){return r.text()}).then(function(t){return cache[n]=t.replace(/\f/g,'')})}
var OWN={c_lineas:'sp_asignar_automatico',c_ofertas:'sp_cerrar_ofertas_vencidas'};
function extract(t,name,kind){
  var re=kind==='trg'?new RegExp('CREATE OR REPLACE TRIGGER '+name+'\\b[\\s\\S]*?\\n/\\s*(?:\\n|$)','i'):new RegExp('create or replace (?:procedure|function) '+name+'\\b[\\s\\S]*?\\n/\\s*(?:\\n|$)','i');
  var m=re.exec(t);if(!m)return null;var before=t.slice(0,m.index).split('\n');before.pop();var c=[];
  while(before.length&&/^\s*--/.test(before[before.length-1])){c.unshift(before.pop())}
  return (c.length?c.join('\n')+'\n':'')+m[0].replace(/\s+$/,'')}
function showCode(a,i){
  var s=TR[a].steps[i];if(!s)return;
  if(s.k==='sql'){return openModal('<div class="mh"><div><h3>'+esc(s.n)+'</h3><div class="sub">Sentencia que se ejecutó</div></div><button class="btn alt sm" data-a="cerrar" type="button">Cerrar</button></div><pre class="src">'+hl(s.sql,false).replace(/\n/g,'\n')+'</pre>')}
  var name=OWN[s.n]||s.n,kind=s.k==='trg'?'trg':'proc';
  if(['proc','fn','trg','cur'].indexOf(s.k)<0)return openModal('<div class="mh"><div><h3>'+esc(s.n)+'</h3><div class="sub">'+esc(s.d||'')+'</div></div><button class="btn alt sm" data-a="cerrar" type="button">Cerrar</button></div>');
  getScript(s.f).then(function(t){var code=extract(t,name,kind);
    openModal('<div class="mh"><div><h3>'+esc(name)+'</h3><div class="sub">Script '+s.f+' · '+FILES[s.f-1]+'</div></div><button class="btn alt sm" data-a="cerrar" type="button">Cerrar</button></div>'+(s.d?'<p class="sub">En esta acción: '+esc(s.d)+'</p>':'')+'<pre class="src">'+(code?code.split('\n').map(function(l){return hl(l,false)}).join('\n'):'No se encontró el objeto en el script.')+'</pre>')})}
function openModal(h){var m=$('#modal');m.hidden=false;m.className='modal';m.innerHTML='<div class="box" role="dialog" aria-modal="true">'+h+'</div>'}
function closeModal(){var m=$('#modal');m.hidden=true;m.innerHTML=''}
var TAG={proc:'PROC',fn:'FUNC',trg:'TRIGGER',sql:'SQL',chk:'CHECK',tx:'TX',err:'ERROR',cur:'CURSOR'};
function paintTrace(){
  var h='<header><b>Detrás de escena</b><span class="sub">'+TR.length+' acciones</span><button class="btn alt sm" data-a="limpiar" type="button">Limpiar</button></header>';
  if(!TR.length)h+='<div class="empty">Haz una acción (pedir, publicar, cambiar estado) y aquí verás cada procedimiento, función y trigger que se ejecuta. Toca un paso para ver su código.</div>';
  TR.slice(0,25).forEach(function(t,a){h+='<div class="act'+(t.ok?'':' fail')+'"><h4><span>'+esc(t.title)+'</span><time>'+t.ts.slice(11,19)+'</time></h4>'+t.steps.map(function(s,i){
    var click=['proc','fn','trg','cur','sql'].indexOf(s.k)>-1;var el=click?'button':'div';
    return '<'+el+' class="stp'+(s.ok?'':' bad')+'"'+(click?' type="button" data-a="step" data-x="'+a+':'+i+'"':'')+' style="padding-left:'+(4+s.dep*14)+'px"><span class="tag t-'+s.k+'">'+TAG[s.k]+'</span><span><b class="mono">'+esc(s.n)+'</b>'+(s.d?'<span class="d">'+esc(s.d)+'</span>':'')+'</span>'+(s.f?'<span class="f">script '+s.f+'</span>':'')+'</'+el+'>'}).join('')+'</div>'});
  $('#trace').innerHTML=h;
}
/* ---------- control ---------- */
function renderNav(){var items=NAV[role];if(!items.some(function(i){return i[0]===view}))view=items[0][0];
  $('#nav').innerHTML='<div class="lbl">'+({admin:'Administrador',org:'Organización',don:'Donante'})[role]+'</div>'+items.map(function(i){return '<button type="button" data-a="nav" data-x="'+i[0]+'"'+(i[0]===view?' aria-current="page"':'')+'>'+i[1]+'</button>'}).join('');
  $$('.roles button').forEach(function(b){b.setAttribute('aria-pressed',String(b.getAttribute('data-role')===role))})}
function renderWho(){var w=$('#who');
  if(role==='admin'){w.innerHTML='<option>Administrador del banco</option>';w.disabled=true;return}
  w.disabled=false;var src=role==='org'?S.orgs:S.donantes,ok=function(r){var e=role==='org'?D.est_org[r[2]]:D.est_dnt[r[3]];return e==='ACTIVA'||e==='ACTIVO'};
  var arr=src.slice().sort(function(a,b){return (ok(b)-ok(a))||(a[1]<b[1]?-1:1)}).map(function(r){var e=role==='org'?D.est_org[r[2]]:D.est_dnt[r[3]];return [r[0],r[1]+(ok(r)?'':' ('+e+')')]});
  if(!who||!G(role==='org'?'orgs':'donantes',who))who=(role==='org'?S.orgs.filter(function(o){return D.est_org[o[2]]==='ACTIVA'&&o[4]===1})[0]:S.donantes.filter(function(d){return D.est_dnt[d[3]]==='ACTIVO'&&S.ofertas.some(function(o){return o[1]===d[0]})})[0])[0];
  w.innerHTML=opts(arr,who)}
var V={panel:vPanel,sol:vSol,ofe:vOfe,dir:vDir,comp:vComp,rep:vRep,reg:vReg,bit:vBit,scr:vScr,cat:vCat,mis:vMis,cta:vCta,pub:vPub,mio:vMio};
function render(keep){var y=window.scrollY;renderNav();$('#main').innerHTML=V[view]();if(view==='scr'){$('#scrwhat').textContent=WHAT[scur-1];loadCode(scur);bindCode()}if(keep)window.scrollTo(0,y)}
function bindCode(){
  $('#q').addEventListener('keydown',function(e){if(e.key==='Enter'){e.preventDefault();search(e.shiftKey?-1:1)}});$('#q').addEventListener('input',function(){codeState.q=null;search(1)});
  $('#qnext').onclick=function(){search(1)};$('#qprev').onclick=function(){search(-1)};$('#code').addEventListener('scroll',function(){window.requestAnimationFrame(renderRows)});
  $('#copy').onclick=function(){var b=this;try{navigator.clipboard.writeText(codeState.text||'').then(function(){b.textContent='Copiado'},function(){b.textContent='No se pudo copiar'})}catch(e){b.textContent='No se pudo copiar'}setTimeout(function(){b.textContent='Copiar script'},1800)}}
function reopen(pid){if(pid)solModal(pid)}
var H={
 nav:function(x){view=x;render()},
 cerrar:function(){closeModal()},
 limpiar:function(){TR=[];paintTrace()},
 step:function(x){var p=x.split(':');showCode(+p[0],+p[1])},
 sol:function(x){solModal(+x)},
 q:function(x){qsel=x;render(true)},
 dt:function(x){filt.dir.t=x;render()},
 scr:function(x){scur=+x;render()},
 tog:function(x){x=+x;var isO=filt.dir.t==='org',r=isO?G('orgs',x):G('donantes',x),est=isO?D.est_org[r[2]]:D.est_dnt[r[3]],ok=est==='ACTIVA'||est==='ACTIVO';
   act({accion:isO?'estado_org':'estado_donante',id:x,estado:isO?(ok?'SUSPENDIDA':'ACTIVA'):(ok?'INACTIVO':'ACTIVO')}).then(function(){renderWho();render(true)})},
 estado:function(x){var n=$('#mest').value;act({accion:'estado',p:+x,estado:n}).then(function(r){if(r.ok)toast('Solicitud #'+x+' ahora está '+n);solModal(+x);render(true)})},
 cancel:function(x){act({accion:'cancelar',p:+x}).then(function(r){if(r.ok)toast('Solicitud cancelada');solModal(+x);render(true)})},
 comp:function(x){var se=$('#cs').value.toUpperCase();act({accion:'comprobante',p:+x,serie:se}).then(function(r){if(r.ok){var c=D.comprobantes.filter(function(k){return k[1]===+x})[0];toast('Comprobante '+c[2]+'-'+String(c[3]).padStart(8,'0')+' emitido')}solModal(+x);render(true)})},
 desp:function(x){var p=+x;act({accion:'despacho',p:p,vehiculo:+$('#dv').value,persona:+$('#dp').value,fecha:$('#df').value}).then(function(r){if(r.ok)toast('Despacho registrado');solModal(p);render(true)})},
 cerrarv:function(){act({accion:'cerrar_vencidas'}).then(function(r){if(r.ok)toast(r.valor+' ofertas cerradas');render(true)})},
 add:function(x){var c=+$('#q'+x).value;if(!(c>0))return toast('Escribe una cantidad mayor que cero',true);var e=cart.filter(function(i){return i.l===+x})[0];if(e)e.c+=c;else cart.push({l:+x,c:c});toast('Agregado al pedido');render(true)},
 del:function(x){cart.splice(+x,1);render(true)},
 enviar:function(){var o=myOrg();act({accion:'pedido_manual',org:o[0],items:cart}).then(function(r){
   if(r.ok){cart=[];toast('Solicitud #'+r.valor+' creada en estado PENDIENTE');view='mis';render();solModal(r.valor)}else render(true)})},
 auto:function(){var o=myOrg(),a=+$('#aa').value,c=+$('#ac').value;act({accion:'pedido_auto',org:o[0],alimento:a,cantidad:c}).then(function(r){
   if(r.ok){toast('Solicitud #'+r.valor+' creada y asignada con los lotes que vencen primero');view='mis';render();solModal(r.valor)}else render(true)})},
 pub:function(){var d=myDon();act({accion:'publicar',donante:d[0],ali:+$('#pa').value,marca:$('#pm').value,lote:$('#pl').value,cant:+$('#pc').value,um:+$('#pu').value,peso:+$('#pp').value,costo:+$('#pk').value,venc:$('#pv').value,dir:$('#pd').value,nombre:''}).then(function(r){
   if(r.ok){toast('Oferta #'+r.valor+' publicada');view='mio'}render()})}
};
function onClick(e){var t=e.target.closest('[data-a]');if(!t)return;var f=H[t.getAttribute('data-a')];if(f)f(t.getAttribute('data-x'))}
function onChange(e){var id=e.target.id;
  if(id==='fg'){filt.sol.g=e.target.value;render(true)}else if(id==='fq'){filt.sol.q=e.target.value;render(true);var el=$('#fq');if(el){el.focus();el.setSelectionRange(99,99)}}
  else if(id==='fe'){filt.ofe.e=e.target.value;render(true)}else if(id==='dq'){filt.dir.q=e.target.value;render(true);var d=$('#dq');if(d){d.focus();d.setSelectionRange(99,99)}}
  else if(id==='cq'){filt.cat.q=e.target.value;render(true);var c=$('#cq');if(c){c.focus();c.setSelectionRange(99,99)}}
  else if(id==='cu'){filt.cat.u=e.target.value;render(true)}else if(id==='cc'){filt.cat.c=e.target.checked;render(true)}
  else if(id==='who'){who=+e.target.value;cart=[];render()}}
function boot(){
  refresh().then(function(){
    renderWho();render();paintTrace();
    document.addEventListener('click',onClick);document.addEventListener('change',onChange);document.addEventListener('input',function(e){if(['fq','dq','cq'].indexOf(e.target.id)>-1)onChange(e)});
    document.addEventListener('keydown',function(e){if(e.key==='Escape')closeModal()});
    $$('.roles button').forEach(function(b){b.onclick=function(){role=b.getAttribute('data-role');who=null;view='';renderWho();render()}});
    $('#btrace').onclick=function(){showTrace=!showTrace;this.setAttribute('aria-pressed',String(showTrace));$('#trace').style.display=showTrace?'':'none';$('#shell').className='shell'+(showTrace?'':' notrace')};
    $('#breset').onclick=function(){if(!confirm('Se vuelve a crear la base desde los scripts y se pierden los cambios hechos. ¿Continuar?'))return;api('/api/accion',{accion:'reset'}).then(function(){CONS=null;cart=[];refresh().then(function(){renderWho();render();paintTrace();toast('Base recreada desde los scripts')})})};
  }).catch(function(e){console.error(e);$('#main').innerHTML='<div class="note">No se pudo leer la base. ¿Está corriendo el servidor?</div>'})}
boot();
})();
