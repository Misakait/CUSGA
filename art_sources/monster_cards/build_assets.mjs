// 怪物卡的 SVG 原稿：复用技能卡调色板，只绘制信息区和边框，游戏内不需要生成工具。
import { mkdir, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { resolve, dirname } from 'node:path';
import { palettes } from '../skill_cards/build_assets.mjs';

// 全部结构使用整数坐标；缩放时由 Godot 的最近邻采样保留像素轮廓。
const rect = (x,y,w,h,c) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${c}"/>`;
const path = (d,c) => `<path d="${d}" fill="${c}"/>`;
const step = (x,y,w,h,c) => path(`M${x+3} ${y}H${x+w-3}V${y+2}H${x+w-1}V${y+4}H${x+w}V${y+h-4}H${x+w-1}V${y+h-2}H${x+w-3}V${y+h}H${x+3}V${y+h-2}H${x+1}V${y+h-4}H${x}V${y+4}H${x+1}V${y+2}H${x+3}Z`,c);
const svg = (w,h,s) => `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" shape-rendering="crispEdges">\n${s}\n</svg>\n`;

function front(key) {
  // 五行键只选颜色，立绘由 Godot 独立绑定，换怪时无需复制卡框。
  const p=palettes[key];
  // 100×140 的切角外轮廓和阴影匹配场景的点击矩形。
  let s=step(1,3,98,137,'#38333b')+step(0,0,100,137,p.ink)
    +step(2,2,96,133,p.shade)+step(3,3,94,129,p.main);
  s+=rect(7,3,86,2,p.light)+rect(3,7,2,119,p.light)+rect(7,130,86,2,p.ink);
  // 顶部名称、五行条和五行属性列表只承载动态信息，不预留插画区域。
  // 名称使用深色底，动态信息只保留首尾两条，立绘由中央透明精灵覆盖。
  s+=step(6,6,88,20,'#242538')+rect(10,25,80,1,p.shade);
  s+=rect(8,14,2,4,p.main)+rect(90,14,2,4,p.main);
  // 五条等高信息行用浅底色区分，数值列留足空间以容纳三位以上数字。
  // 五维表在详情里查看。原表位置铺浅色天光、远山与台座，给深色像素剪影留对比。
  s+=step(6,26,88,88,p.ink)+rect(8,28,84,84,p.light);
  s+=rect(8,48,84,49,p.paper);
  s+=path('M8 44H16V41H24V38H32V41H37V44H43V48H8ZM62 48V44H68V41H81V38H92V48Z',p.paper);
  s+=path('M8 75H13V70H17V66H21V73H25V79H32V83H55V79H64V73H69V66H74V60H80V67H84V71H92V112H8Z',p.light);
  s+=path('M8 90H16V87H24V94H32V97H76V92H84V88H92V112H8Z',p.main);
  s+=rect(10,96,9,2,p.light)+rect(81,99,7,2,p.light)+rect(14,105,8,2,p.light);
  s+=path('M21 104H28V102H72V104H79V107H72V109H28V107H21Z',p.shade);
  s+=step(7,115,86,16,p.paper)+rect(70,116,20,14,p.main);
  s+=path('M11 122H13V120H15V122H17V124H15V126H13V124H11Z',p.shade);
  s+=rect(53,122,11,2,p.light)+rect(65,121,2,4,p.shade);
  return svg(100,140,s);
}
const icons={
  physical: path('M8 0H11V3H9V5H7V7H5V9H3V7H1V5H3V7H4V5H6V3H8Z','#ad5b42')+rect(8,1,2,2,'#fff2c5'),
  magic: path('M5 0H7V3H10V5H12V7H9V9H7V12H5V9H2V7H0V5H3V3H5Z','#4b8db8')+rect(5,4,2,4,'#d2f5ff')+rect(4,5,4,2,'#d2f5ff'),
  armor: path('M1 0H11V8H9V10H7V12H5V10H3V8H1Z','#68946f')+path('M3 2H6V9H5V7H3Z','#c6e6ae'),
  ward: path('M6 0H8V2H11V4H12V8H10V10H8V12H4V10H2V8H0V4H1V2H4V0Z','#8e79ac')+path('M5 3H7V5H9V7H7V9H5V7H3V5H5Z','#f1e0ff'),
  speed: path('M5 0H10L7 5H11L3 12L5 7H1Z','#b4863c')+path('M6 1H8L5 6H3Z','#fff1b0'),
};

// 默认根目录从原稿位置定位，允许在其他工作目录运行导出。
const root=resolve(dirname(fileURLToPath(import.meta.url)),'../..');
const out=resolve(root,'res/monstercard');
await mkdir(out,{recursive:true});
for(const key of Object.keys(palettes)) await writeFile(resolve(out,`${key}_monster.svg`),front(key));
for(const [key,s] of Object.entries(icons)) await writeFile(resolve(out,`${key}_stat.svg`),svg(12,12,s));
// 保留通用入口路径，供编辑器在怪物尚未初始化时显示预览。
await writeFile(resolve(out,'monster_frame.svg'),front('universal'));
console.log('已导出 6 种五行怪物卡面和 5 个属性图标。');
