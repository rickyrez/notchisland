using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Net.Http;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading.Tasks;

namespace NotchIsland
{
    public readonly record struct LyricLine(double Time, string Text);

    /// <summary>
    /// Lirik tersinkron dari LRCLIB (https://lrclib.net), database lirik publik.
    /// Tidak disimpan ke disk, hanya di-cache di memori.
    /// </summary>
    public static class LyricsService
    {
        private static readonly HttpClient Http = CreateClient();
        private static readonly ConcurrentDictionary<string, List<LyricLine>> Cache = new();

        private static HttpClient CreateClient()
        {
            var c = new HttpClient { Timeout = TimeSpan.FromSeconds(10) };
            c.DefaultRequestHeaders.UserAgent.ParseAdd("NotchIsland/1.0 (personal use)");
            return c;
        }

        public static async Task<List<LyricLine>> FetchAsync(string title, string artist, double duration)
        {
            var t = Clean(title);
            var a = Clean(artist);
            // Judul YouTube sering "Artis - Lagu" dan artisnya nama channel
            if (string.IsNullOrEmpty(a) || a.EndsWith("VEVO", StringComparison.OrdinalIgnoreCase))
            {
                var parts = t.Split(" - ");
                if (parts.Length >= 2) { a = parts[0]; t = string.Join(" - ", parts.Skip(1)); }
            }
            var key = (a + "|" + t).ToLowerInvariant();
            if (Cache.TryGetValue(key, out var hit)) return hit;

            var lines = await SearchAsync($"track_name={Uri.EscapeDataString(t)}&artist_name={Uri.EscapeDataString(a)}", duration)
                        ?? await SearchAsync($"q={Uri.EscapeDataString(a + " " + t)}", duration)
                        ?? new List<LyricLine>();
            Cache[key] = lines;
            return lines;
        }

        private static async Task<List<LyricLine>?> SearchAsync(string query, double duration)
        {
            try
            {
                var json = await Http.GetStringAsync("https://lrclib.net/api/search?" + query);
                using var doc = JsonDocument.Parse(json);
                var cands = new List<(double dur, string lrc)>();
                foreach (var e in doc.RootElement.EnumerateArray())
                {
                    if (!e.TryGetProperty("syncedLyrics", out var sl) || sl.ValueKind != JsonValueKind.String) continue;
                    var lrc = sl.GetString();
                    if (string.IsNullOrWhiteSpace(lrc)) continue;
                    double d = e.TryGetProperty("duration", out var dp) && dp.ValueKind == JsonValueKind.Number ? dp.GetDouble() : 9999;
                    cands.Add((d, lrc));
                }
                if (duration > 0) cands = cands.OrderBy(c => Math.Abs(c.dur - duration)).ToList();
                foreach (var c in cands)
                {
                    // durasi beda jauh = versi rekaman lain = lirik tidak sinkron
                    if (duration > 0 && Math.Abs(c.dur - duration) > 4) break;
                    var lines = Parse(c.lrc);
                    if (lines.Count == 0) continue;
                    if (duration > 0 && lines[^1].Time > duration + 8) continue;
                    return lines;
                }
            }
            catch { }
            return null;
        }

        private static readonly Regex Stamp = new(@"\[(\d{1,3}):(\d{1,2}(?:[.:]\d{1,3})?)\]", RegexOptions.Compiled);

        public static List<LyricLine> Parse(string lrc)
        {
            var list = new List<LyricLine>();
            foreach (var raw in lrc.Split('\n'))
            {
                var ms = Stamp.Matches(raw);
                if (ms.Count == 0) continue;
                var last = ms[^1];
                var text = raw[(last.Index + last.Length)..].Trim();
                foreach (Match m in ms)
                {
                    double min = double.Parse(m.Groups[1].Value, CultureInfo.InvariantCulture);
                    double sec = double.Parse(m.Groups[2].Value.Replace(':', '.'), CultureInfo.InvariantCulture);
                    list.Add(new LyricLine(min * 60 + sec, text));
                }
            }
            return list.OrderBy(l => l.Time).ToList();
        }

        private static string Clean(string s)
        {
            var r = s ?? "";
            foreach (var pat in new[] { @"\(.*?\)", @"\[.*?\]", @"(?i)\s*-\s*topic$", @"(?i)vevo$",
                                        @"(?i)official\s+(music\s+)?(video|audio|lyric video)", @"(?i)\blyrics?\b" })
                r = Regex.Replace(r, pat, "");
            return r.Trim();
        }
    }
}
