// @id mood-statistics
// @name 心情统计
// @version 1.0.0
// @author Todays
// @description 统计每种心情的出现次数与占比，并展示最常出现的心情
// @permissions mood.read

// Todays 示例插件：心情统计
//
// 插件约定：
// - 宿主注入全局对象 Todays，提供受控 API（见 docs/PLUGIN_API.md）；
// - 插件定义 async function main()，返回 JSON 可序列化结果；
// - 插件只能调用已授权的 API；未授权调用会被宿主拒绝并抛错。

async function main() {
  var moods = await Todays.getMoods({});
  var types = await Todays.getMoodTypes();

  var counts = {};
  for (var i = 0; i < moods.length; i++) {
    var id = moods[i].moodTypeId;
    counts[id] = (counts[id] || 0) + 1;
  }

  var total = moods.length;
  var rows = [];
  var topId = null;
  var topCount = 0;
  for (var j = 0; j < types.length; j++) {
    var t = types[j];
    var c = counts[t.id] || 0;
    if (c > 0) {
      rows.push({
        id: t.id,
        name: t.name,
        count: c,
        percent: total === 0 ? 0 : Math.round((c / total) * 1000) / 10,
      });
      if (c > topCount) {
        topCount = c;
        topId = t.id;
      }
    }
  }
  rows.sort(function (a, b) { return b.count - a.count; });

  var topName = null;
  for (var k = 0; k < types.length; k++) {
    if (types[k].id === topId) topName = types[k].name;
  }

  return {
    title: '心情统计',
    totalDays: total,
    topMood: topName,
    topCount: topCount,
    rows: rows,
  };
}
