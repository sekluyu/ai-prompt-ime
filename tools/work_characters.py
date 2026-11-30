"""Generate work-to-character entries from the pinned MTT tag snapshot."""
import argparse
import csv
import re
from collections import Counter
from pathlib import Path

from ranking import PREFIX

ROOT = Path(__file__).resolve().parents[1]
INDEX = ROOT / 'data/work_characters.tsv'
WORK = '〔作品〕'
CHARACTER = '〔作品角色〕'
HAN = re.compile(r'[\u3400-\u9fff]+')
ALIASES = {
    'blue_archive': {'碧蓝档案': 'bilandangan', '蔚蓝档案': 'weilandangan', '蓝色档案': 'lansedangan'},
    'honkai:_star_rail': {'星穹铁道': 'xingqiongtiedao'},
}


def load_index():
    with INDEX.open(encoding='utf-8', newline='') as stream:
        return list(csv.DictReader(stream, delimiter='\t'))


def merge_work_entries(rows):
    index = {(row['code'], row['tag'].removeprefix(PREFIX)): row for row in rows}
    for entry in load_index():
        code, tag = entry['code'], entry['tag']
        existing = index.get((code, tag))
        if existing:
            existing['zh'] = entry['zh']
            existing['weight'] = max(int(existing['weight']), int(entry['weight']))
        else:
            item = dict(entry, tag=PREFIX + tag, role='alias')
            rows.append(item)


def generate(source, output):
    from pypinyin import lazy_pinyin

    def names(row):
        return [part.strip() for part in re.split('[,，]', row['cn_name']) if part.strip()]

    def normalize_title(value):
        return re.sub(r'[\s:：·！!《》]+', '', value)

    def title(row):
        parts = names(row)
        if not parts:
            return ''
        cleaned = normalize_title(parts[0])
        return cleaned if HAN.fullmatch(cleaned) else ''

    with source.open(encoding='utf-8-sig', newline='') as stream:
        rows = list(csv.DictReader(stream))
    works = {row['name']: title(row) for row in rows if row['category'] == '3'}
    display_names = {name for name in works.values() if name}
    work_codes = {}
    for tag, name in works.items():
        if name:
            code = ''.join(lazy_pinyin(name)).replace('ü', 'v')
            if re.fullmatch('[a-z]+', code):
                work_codes[tag] = {name: code, **ALIASES.get(tag, {})}

    title_counts = Counter(name for name in works.values() if name)
    by_name = {name: tag for tag, name in works.items() if title_counts[name] == 1}
    code_counts = Counter(code for labels in work_codes.values() for code in set(labels.values()))
    members = {}
    for row in rows:
        if row['category'] != '4':
            continue
        tag = row['name']
        suffixes = set(re.findall(r'_\(([^()]+)\)', tag))
        parents = suffixes.intersection(works)
        titles = {normalize_title(name) for name in re.findall(r'《([^》]+)》', row['wiki'] or '')}
        if 'arknights' in parents and '明日方舟终末地' in titles:
            parents = {'arknights:_endfield'}
        if not parents:
            # Unsuffixed character tags sometimes have an explicit work title in
            # the source wiki. Ignore bare search aliases shared across works.
            aliases = {normalize_title(name) for name in names(row)}
            parents = {by_name[name] for name in titles & aliases if name in by_name}
        if len(parents) != 1:
            continue
        parent = next(iter(parents))
        if parent not in work_codes:
            continue
        labels = names(row)
        label = labels[0] if labels else tag
        label = re.sub(r'[（(][^()（）]+[)）]$', '', label).strip() if HAN.search(label) else tag
        if not label or label in display_names or any(c in label for c in '\t\r\n〔〕'):
            label = tag
        members.setdefault(parent, []).append((tag, label, int(row['post_count'] or 0)))

    result = {}
    for parent, entries in members.items():
        for name, code in work_codes[parent].items():
            if code_counts[code] != 1:
                continue
            result[code, parent] = [parent, name + WORK, code, 0]
            for tag, label, weight in entries:
                result[code, tag] = [tag, label + CHARACTER, code, weight]
    with output.open('w', encoding='utf-8', newline='') as stream:
        writer = csv.writer(stream, delimiter='\t', lineterminator='\n')
        writer.writerow(['tag', 'zh', 'code', 'weight'])
        writer.writerows(result[key] for key in sorted(result))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('--output', type=Path, default=INDEX)
    args = parser.parse_args()
    generate(args.source, args.output)
