/// three.js 手办：内置脚本 + 起手模板。
///
/// 主人要的是「用前端 three.js 搞手办」，走潮玩路线（比例夸张、色块干净、
/// 亚克力磨砂质感），并且他电脑没显卡——所以图不能靠 ComfyUI，得靠手机 GPU。
///
/// 两个麻烦点，这里一起解决：
/// 1. 她的手办 HTML 是一段字符串（iframe srcdoc / WebView loadHtmlString），
///    相对路径引不到脚本。→ 存的时候只写占位符 `<!--FEIYU_THREE-->`，
///    渲染前把脚本源码内联进去。
/// 2. 从零写 three.js 一定是灰底方块。→ 给一份能直接抄的展示台模板：
///    转台、三点光、环境反射、软阴影、色调映射、拖拽旋转缩放。
library;

import 'package:flutter/services.dart' show rootBundle;

/// 她在 HTML 里写这一行，渲染时会被替换成 three.js 的源码。
const String kThreeMarker = '<!--FEIYU_THREE-->';

/// three.js 脚本的 asset 路径（r157，UMD 构建，MIT）。
const String kThreeAsset = 'assets/vendor/three.min.js';

const String kThreeLicense = 'three.js r157 · MIT · https://threejs.org';

/// 只读一次：六百多 KB，每次打开都读一遍没必要。
String? _cached;

Future<String> loadThreeSource() async {
  final String? hit = _cached;
  if (hit != null) return hit;
  final String source = await rootBundle.loadString(kThreeAsset);
  _cached = source;
  return source;
}

/// 真的用得上 three.js 吗（她写了 THREE. 或占位符）。
bool usesThree(String html) =>
    html.contains(kThreeMarker) || RegExp(r'\bTHREE\s*\.').hasMatch(html);

/// 把占位符换成脚本源码。没有占位符就原样返回（她可能没用 three.js）。
String inlineThree(String html, String source) {
  if (!html.contains(kThreeMarker)) return html;
  final String tag = '<script>\n$source\n</script>';
  return html.replaceAll(kThreeMarker, tag);
}

/// 起手模板：一套调好的潮玩展示台。
///
/// 她要做的只有两件事：`spec()` 里写零件的尺寸/颜色，`build()` 里把零件拼起来。
/// 光、反射、阴影、转台、交互都已经就位。
const String kThreeToyTemplate = '''<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>潮玩展示台</title>
<style>
  html,body{margin:0;height:100%;overflow:hidden;background:#0b1114;color:#e8f1ee;
    font:14px/1.5 system-ui,-apple-system,"PingFang SC",sans-serif;touch-action:none}
  #stage{position:fixed;inset:0}
  #hud{position:fixed;left:16px;bottom:16px;color:#93a5a8;letter-spacing:.08em;font-size:12px}
  #title{position:fixed;left:16px;top:16px;font-weight:700;font-size:18px}
  #title small{display:block;font-weight:400;font-size:11px;color:#93a5a8;letter-spacing:.14em}
</style></head>
<body>
<div id="stage"></div>
<div id="title">FIGURE<small>DESIGNER TOY · DRAG TO ROTATE</small></div>
<div id="hud">拖一下转起来 · 双指/滚轮缩放</div>
$kThreeMarker
<script>
(function(){
  const stage=document.getElementById('stage');

  // ---- 渲染器与色调 ----
  // preserveDrawingBuffer: 不开它，toDataURL 截出来是黑的——
  // 截图（look 工具）就白费了。代价可以忽略。
  const renderer=new THREE.WebGLRenderer({antialias:true,alpha:false,preserveDrawingBuffer:true});
  renderer.setPixelRatio(Math.min(devicePixelRatio||1,2));
  renderer.setSize(innerWidth,innerHeight);
  renderer.outputColorSpace=THREE.SRGBColorSpace;
  renderer.toneMapping=THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure=1.05;
  renderer.shadowMap.enabled=true;
  renderer.shadowMap.type=THREE.PCFSoftShadowMap;
  stage.appendChild(renderer.domElement);

  const scene=new THREE.Scene();
  scene.background=new THREE.Color(0x0b1114);
  scene.fog=new THREE.Fog(0x0b1114,9,22);

  const camera=new THREE.PerspectiveCamera(32,innerWidth/innerHeight,0.1,100);
  camera.position.set(2.6,2.1,4.4);
  camera.lookAt(0,1.05,0);

  // ---- 环境反射：用几块自发光面片现场烘一张，不引 HDR 文件 ----
  function studioEnv(){
    const s=new THREE.Scene();
    const box=new THREE.BoxGeometry();
    const mats=[
      new THREE.MeshBasicMaterial({color:0x2a3b44,side:THREE.BackSide}),
    ];
    const room=new THREE.Mesh(box,new THREE.MeshBasicMaterial({color:0x18232b,side:THREE.BackSide}));
    s.add(room);
    const panel=(w,h,color,x,y,z,ry)=>{
      const m=new THREE.Mesh(new THREE.PlaneGeometry(w,h),
        new THREE.MeshBasicMaterial({color:color,side:THREE.DoubleSide}));
      m.position.set(x,y,z); m.rotation.y=ry||0; s.add(m); return m;
    };
    panel(6,4,0xffffff,-3.4,2.4,0,Math.PI/2);   // 主光方向的大柔光箱
    panel(4,3,0x9fd8ff, 3.4,1.6,1.2,-Math.PI/2); // 冷色补光
    panel(5,2,0xffd9a0, 0,3.4,-3.2,0);            // 顶部暖光
    const pmrem=new THREE.PMREMGenerator(renderer);
    const rt=pmrem.fromScene(s,0.04);
    pmrem.dispose();
    return rt.texture;
  }
  scene.environment=studioEnv();
  scene.environmentIntensity=0.85;

  // ---- 灯：主光投影 + 轮廓光 ----
  const key=new THREE.DirectionalLight(0xfff4e0,2.4);
  key.position.set(3.2,5.2,3.6);
  key.castShadow=true;
  key.shadow.mapSize.set(1024,1024);
  key.shadow.camera.left=-4;key.shadow.camera.right=4;
  key.shadow.camera.top=4;key.shadow.camera.bottom=-1;
  key.shadow.radius=4;key.shadow.bias=-0.0008;
  scene.add(key);

  const rim=new THREE.DirectionalLight(0x8fd8ff,1.6);
  rim.position.set(-3.6,2.4,-2.8);
  scene.add(rim);

  scene.add(new THREE.HemisphereLight(0xbdd8e0,0x141c20,0.55));

  // ---- 潮玩台座：磨砂圆盘 + 细边 ----
  const baseMat=new THREE.MeshStandardMaterial({color:0x1a242a,roughness:0.42,metalness:0.15});
  const base=new THREE.Mesh(new THREE.CylinderGeometry(1.75,1.85,0.16,72),baseMat);
  base.position.y=-0.08; base.receiveShadow=true; scene.add(base);

  const ring=new THREE.Mesh(new THREE.TorusGeometry(1.78,0.012,16,96),
    new THREE.MeshStandardMaterial({color:0xd9b26a,roughness:0.3,metalness:0.9}));
  ring.rotation.x=Math.PI/2; ring.position.y=0.005; scene.add(ring);

  // 柔和落地阴影（模型自己在台座上投，另外补一层"接触阴影"更稳）
  const contact=new THREE.Mesh(new THREE.CircleGeometry(1.6,64),
    new THREE.ShadowMaterial({color:0x000000,opacity:0.32}));
  contact.rotation.x=-Math.PI/2; contact.position.y=0.004; contact.receiveShadow=true;
  scene.add(contact);

  // ---- 材质速查：她照着用，别自己乱调 ----
  const MAT={
    vinyl:(c)=>new THREE.MeshStandardMaterial({color:c,roughness:0.55,metalness:0.02}), // 磨砂搪胶
    gloss:(c)=>new THREE.MeshStandardMaterial({color:c,roughness:0.16,metalness:0.05}), // 亮面亚克力
    metal:(c)=>new THREE.MeshStandardMaterial({color:c,roughness:0.28,metalness:0.92}), // 金属漆
    clear:(c)=>new THREE.MeshPhysicalMaterial({color:c,roughness:0.05,metalness:0,
              transmission:0.75,thickness:0.6,transparent:true,opacity:0.9}),        // 透明件
  };

  // ===== 她要改的只有这一段：把零件拼成一个东西 =====
  const figure=new THREE.Group();

  function part(geometry,material,x,y,z,rot){
    const m=new THREE.Mesh(geometry,material);
    m.position.set(x||0,y||0,z||0);
    if(rot) m.rotation.set(rot[0]||0,rot[1]||0,rot[2]||0);
    m.castShadow=true; m.receiveShadow=true;
    figure.add(m); return m;
  }

  // 示例：一个"圆头小机器人"——换成你要做的角色
  part(new THREE.SphereGeometry(0.34,48,32), MAT.vinyl(0x6b5b95), 0, 1.62, 0);
  part(new THREE.CapsuleGeometry(0.36,0.5,24,48), MAT.vinyl(0x8f7bb8), 0, 0.96, 0);
  part(new THREE.CylinderGeometry(0.1,0.1,0.5,32), MAT.metal(0xd9b26a), 0.42, 1.02, 0, [0,0,-0.3]);
  part(new THREE.CylinderGeometry(0.1,0.1,0.5,32), MAT.metal(0xd9b26a), -0.42, 1.02, 0, [0,0,0.3]);
  part(new THREE.BoxGeometry(0.5,0.18,0.36), MAT.clear(0x7cbb6a), 0, 1.58, 0.28);
  // ===== 到此为止 =====

  figure.position.y=0.02;
  scene.add(figure);

  // ---- 交互：拖拽转、滚轮/双指缩放，带阻尼 ----
  let yaw=-0.35, pitch=0.06, dist=5.6, targetY=1.05;
  let dragging=false, lastX=0, lastY=0, pinch=0;
  const el=renderer.domElement;

  function apply(){
    const cy=Math.cos(pitch);
    camera.position.set(
      Math.sin(yaw)*dist*cy,
      targetY+Math.sin(pitch)*dist,
      Math.cos(yaw)*dist*cy
    );
    camera.lookAt(0,targetY,0);
  }
  apply();

  el.addEventListener('pointerdown',e=>{dragging=true;lastX=e.clientX;lastY=e.clientY;el.setPointerCapture(e.pointerId)});
  el.addEventListener('pointermove',e=>{
    if(!dragging)return;
    yaw-=(e.clientX-lastX)*0.008;
    pitch=Math.max(-0.35,Math.min(0.85,pitch+(e.clientY-lastY)*0.006));
    lastX=e.clientX;lastY=e.clientY;apply();
  });
  const stop=e=>{dragging=false;};
  el.addEventListener('pointerup',stop);
  el.addEventListener('pointercancel',stop);
  el.addEventListener('wheel',e=>{
    e.preventDefault();
    dist=Math.max(2.2,Math.min(11,dist+e.deltaY*0.0035));apply();
  },{passive:false});
  el.addEventListener('touchmove',e=>{
    if(e.touches.length===2){
      const d=Math.hypot(e.touches[0].clientX-e.touches[1].clientX,
                         e.touches[0].clientY-e.touches[1].clientY);
      if(pinch) dist=Math.max(2.2,Math.min(11,dist+(pinch-d)*0.01));
      pinch=d; apply();
    }
  },{passive:true});
  el.addEventListener('touchend',()=>{pinch=0});

  let idle=0;
  function loop(t){
    const dt=(t||0)/1000;
    // 没人操作时慢慢自转，像真的转台
    if(!dragging && !pinch){ yaw+=0.0016*(dt>0?1:0); apply(); }
    renderer.render(scene,camera);
    requestAnimationFrame(loop);
  }
  requestAnimationFrame(loop);

  addEventListener('resize',()=>{
    camera.aspect=innerWidth/innerHeight;camera.updateProjectionMatrix();
    renderer.setSize(innerWidth,innerHeight);
  });
})();
</script>
</body></html>
''';
