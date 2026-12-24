import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';

// The icons a note (or a resource category) can carry: the web's curated
// Lucide set under the same keys (they are stored in the database), and its
// emoji. Generated from frontend/src/components/campaigns/campaignIcons.tsx
// and campaignEmoji.ts; keep the keys in step with them.

/// key: (icon, search keywords). The key is searchable too.
const Map<String, (IconData, List<String>)> campaignIcons = {
  // People & creatures
  'user': (LucideIcons.user, ['person', 'character', 'npc', 'profile']),
  'users': (LucideIcons.users, ['group', 'party', 'faction', 'people']),
  'person': (LucideIcons.personStanding, ['standing', 'figure', 'human']),
  'baby': (LucideIcons.baby, ['child', 'infant']),
  'skull': (LucideIcons.skull, ['death', 'undead', 'dead', 'danger', 'bone']),
  'ghost': (LucideIcons.ghost, ['spirit', 'undead', 'haunt', 'phantom']),
  'mask': (LucideIcons.venetianMask, ['disguise', 'rogue', 'thief', 'carnival', 'identity']),
  'drama': (LucideIcons.drama, ['theatre', 'roleplay', 'comedy', 'tragedy']),
  'theater': (LucideIcons.theater, ['stage', 'performance', 'play']),
  'smile': (LucideIcons.smile, ['happy', 'face', 'friendly', 'mood']),
  'heart': (LucideIcons.heart, ['love', 'health', 'hp', 'affection']),
  'heartbreak': (LucideIcons.heartCrack, ['broken', 'grief', 'betrayal']),
  'pulse': (LucideIcons.heartPulse, ['health', 'vitals', 'life', 'medic']),
  'brain': (LucideIcons.brain, ['mind', 'psychic', 'intellect', 'memory']),
  'psionics': (LucideIcons.brainCircuit, ['psychic', 'mind', 'mental', 'telepathy']),
  'eye': (LucideIcons.eye, ['sight', 'vision', 'watch', 'perception', 'scry']),
  'ear': (LucideIcons.ear, ['hearing', 'listen', 'sound']),
  'hand': (LucideIcons.hand, ['palm', 'touch', 'grasp']),
  'glasses': (LucideIcons.glasses, ['spectacles', 'sage', 'scholar', 'read']),
  'footprints': (LucideIcons.footprints, ['tracks', 'trail', 'tracking', 'steps']),
  'paw': (LucideIcons.pawPrint, ['animal', 'beast', 'track', 'creature']),
  'dog': (LucideIcons.dog, ['hound', 'wolf', 'beast', 'companion']),
  'cat': (LucideIcons.cat, ['feline', 'familiar', 'beast']),
  'rabbit': (LucideIcons.rabbit, ['hare', 'bunny', 'critter']),
  'rat': (LucideIcons.rat, ['vermin', 'mouse', 'rodent', 'plague']),
  'bird': (LucideIcons.bird, ['raven', 'crow', 'hawk', 'flight', 'messenger']),
  'fish': (LucideIcons.fish, ['sea', 'river', 'aquatic', 'food']),
  'turtle': (LucideIcons.turtle, ['tortoise', 'shell', 'slow']),
  'snail': (LucideIcons.snail, ['slug', 'slow', 'shell']),
  'worm': (LucideIcons.worm, ['grub', 'larva', 'bait']),
  'bug': (LucideIcons.bug, ['insect', 'beetle', 'swarm', 'vermin']),
  'bone': (LucideIcons.bone, ['skeleton', 'remains', 'undead']),
  'shell': (LucideIcons.shell, ['sea', 'spiral', 'beach']),
  'egg': (LucideIcons.egg, ['hatch', 'nest', 'clutch']),
  // Combat & equipment
  'swords': (LucideIcons.swords, ['battle', 'combat', 'fight', 'war', 'duel']),
  'sword': (LucideIcons.sword, ['blade', 'weapon', 'melee']),
  'axe': (LucideIcons.axe, ['weapon', 'chop', 'barbarian', 'hatchet']),
  'shield': (LucideIcons.shield, ['defense', 'guard', 'protection', 'armor']),
  'shieldhalf': (LucideIcons.shieldHalf, ['defense', 'partial', 'armor']),
  'shieldalert': (LucideIcons.shieldAlert, ['warning', 'threat', 'defense']),
  'bomb': (LucideIcons.bomb, ['explosive', 'blast', 'trap']),
  'target': (LucideIcons.target, ['goal', 'objective', 'quest', 'aim', 'bullseye']),
  'crosshair': (LucideIcons.crosshair, ['aim', 'precision', 'sniper', 'focus']),
  'anvil': (LucideIcons.anvil, ['forge', 'blacksmith', 'craft', 'smith']),
  'hammer': (LucideIcons.hammer, ['craft', 'smith', 'tool', 'build']),
  'pickaxe': (LucideIcons.pickaxe, ['mine', 'dig', 'dwarf', 'tool']),
  'shovel': (LucideIcons.shovel, ['dig', 'grave', 'excavate', 'tool']),
  'wrench': (LucideIcons.wrench, ['tool', 'repair', 'tinker', 'artificer']),
  'cog': (LucideIcons.cog, ['gear', 'machine', 'clockwork', 'mechanism']),
  'scissors': (LucideIcons.scissors, ['cut', 'shears', 'tailor']),
  'backpack': (LucideIcons.backpack, ['inventory', 'gear', 'pack', 'equipment']),
  'luggage': (LucideIcons.luggage, ['travel', 'baggage', 'trunk']),
  'briefcase': (LucideIcons.briefcase, ['case', 'business', 'job']),
  'package': (LucideIcons.package, ['parcel', 'crate', 'delivery', 'cargo']),
  'box': (LucideIcons.box, ['crate', 'chest', 'container', 'storage']),
  'shoppingbag': (LucideIcons.shoppingBag, ['purchase', 'merchant', 'buy', 'shop']),
  'shirt': (LucideIcons.shirt, ['clothes', 'armor', 'garment', 'apparel']),
  // Magic & the arcane
  'wand': (LucideIcons.wand, ['magic', 'spell', 'wizard', 'cast']),
  'wandsparkles': (LucideIcons.wandSparkles, ['magic', 'enchant', 'spell', 'cast']),
  'sparkles': (LucideIcons.sparkles, ['magic', 'shine', 'special', 'enchanted']),
  'flame': (LucideIcons.flame, ['fire', 'burn', 'torch', 'heat']),
  'lightning': (LucideIcons.zap, ['bolt', 'shock', 'thunder', 'electric', 'energy']),
  'potion': (LucideIcons.flaskRound, ['flask', 'alchemy', 'elixir', 'brew']),
  'alchemy': (LucideIcons.flaskConical, ['flask', 'potion', 'chemistry', 'brew']),
  'testtube': (LucideIcons.testTube, ['experiment', 'lab', 'alchemy', 'sample']),
  'portal': (LucideIcons.switchCamera, ['teleport', 'gate', 'planar', 'travel']),
  'orbit': (LucideIcons.orbit, ['planar', 'astral', 'celestial', 'cycle']),
  'infinity': (LucideIcons.infinity, ['eternal', 'endless', 'loop']),
  'radiation': (LucideIcons.radiation, ['hazard', 'toxic', 'fallout', 'danger']),
  'biohazard': (LucideIcons.biohazard, ['disease', 'toxic', 'plague', 'danger']),
  'magnet': (LucideIcons.magnet, ['attract', 'force', 'pull']),
  'aperture': (LucideIcons.aperture, ['lens', 'focus', 'portal', 'eye']),
  // Places & structures
  'castle': (LucideIcons.castle, ['keep', 'fortress', 'stronghold', 'palace']),
  'tower': (LucideIcons.towerControl, ['spire', 'watchtower', 'keep']),
  'house': (LucideIcons.house, ['home', 'building', 'dwelling', 'shelter']),
  'building': (LucideIcons.building, ['city', 'structure', 'office', 'urban']),
  'hotel': (LucideIcons.hotel, ['inn', 'tavern', 'lodging', 'rest']),
  'store': (LucideIcons.store, ['shop', 'merchant', 'market', 'trade']),
  'warehouse': (LucideIcons.warehouse, ['storage', 'depot', 'stock']),
  'factory': (LucideIcons.factory, ['industry', 'workshop', 'production']),
  'school': (LucideIcons.school, ['academy', 'college', 'learn']),
  'hospital': (LucideIcons.hospital, ['infirmary', 'heal', 'medic', 'clinic']),
  'church': (LucideIcons.church, ['temple', 'shrine', 'cathedral', 'religion', 'holy']),
  'landmark': (LucideIcons.landmark, ['monument', 'bank', 'institution', 'government']),
  'library': (LucideIcons.library, ['books', 'archive', 'knowledge', 'study']),
  'vault': (LucideIcons.vault, ['safe', 'treasury', 'secure', 'bank']),
  'brickwall': (LucideIcons.brickWall, ['wall', 'barrier', 'rampart', 'stone']),
  'fence': (LucideIcons.fence, ['barrier', 'border', 'palisade']),
  'dooropen': (LucideIcons.doorOpen, ['entrance', 'exit', 'passage', 'open']),
  'doorclosed': (LucideIcons.doorClosed, ['entrance', 'shut', 'passage', 'locked']),
  'tent': (LucideIcons.tent, ['camp', 'shelter', 'bivouac']),
  'camp': (LucideIcons.tentTree, ['campsite', 'wilderness', 'rest', 'outdoors']),
  // Geography & travel
  'map': (LucideIcons.map, ['atlas', 'region', 'cartography', 'world']),
  'pin': (LucideIcons.mapPin, ['location', 'marker', 'place', 'waypoint']),
  'pinned': (LucideIcons.mapPinned, ['location', 'marked', 'place']),
  'compass': (LucideIcons.compass, ['direction', 'navigate', 'explore', 'bearing']),
  'navigation': (LucideIcons.navigation, ['arrow', 'heading', 'direction']),
  'route': (LucideIcons.route, ['path', 'journey', 'travel', 'road']),
  'signpost': (LucideIcons.signpost, ['direction', 'crossroads', 'marker']),
  'milestone': (LucideIcons.milestone, ['marker', 'progress', 'waypoint']),
  'globe': (LucideIcons.globe, ['world', 'planet', 'earth', 'global']),
  'mountain': (LucideIcons.mountain, ['peak', 'hill', 'highland', 'climb']),
  'mountainsnow': (LucideIcons.mountainSnow, ['peak', 'alpine', 'summit', 'cold']),
  'trees': (LucideIcons.trees, ['forest', 'wood', 'grove', 'nature']),
  'pine': (LucideIcons.treePine, ['tree', 'conifer', 'forest', 'evergreen']),
  'oak': (LucideIcons.treeDeciduous, ['tree', 'forest', 'wood', 'leaf']),
  'palm': (LucideIcons.treePalm, ['tree', 'tropical', 'island', 'beach']),
  'waves': (LucideIcons.waves, ['sea', 'ocean', 'water', 'river', 'tide']),
  'anchor': (LucideIcons.anchor, ['harbor', 'port', 'nautical', 'ship']),
  'ship': (LucideIcons.ship, ['boat', 'vessel', 'sail', 'naval']),
  'sailboat': (LucideIcons.sailboat, ['boat', 'sail', 'yacht', 'sea']),
  'rocket': (LucideIcons.rocket, ['launch', 'space', 'ship', 'sci-fi']),
  'plane': (LucideIcons.plane, ['flight', 'air', 'travel', 'aircraft']),
  'car': (LucideIcons.car, ['vehicle', 'drive', 'auto', 'modern']),
  'truck': (LucideIcons.truck, ['vehicle', 'cargo', 'haul', 'transport']),
  'bike': (LucideIcons.bike, ['bicycle', 'cycle', 'ride']),
  // Weather, sky & nature
  'sun': (LucideIcons.sun, ['day', 'light', 'solar', 'warm']),
  'sunrise': (LucideIcons.sunrise, ['dawn', 'morning', 'east']),
  'sunset': (LucideIcons.sunset, ['dusk', 'evening', 'west']),
  'moon': (LucideIcons.moon, ['night', 'lunar', 'dark']),
  'moonstar': (LucideIcons.moonStar, ['night', 'celestial', 'sky', 'lunar']),
  'star': (LucideIcons.star, ['favorite', 'celestial', 'rating', 'important']),
  'cloud': (LucideIcons.cloud, ['sky', 'overcast', 'weather']),
  'cloudy': (LucideIcons.cloudRain, ['rain', 'storm', 'weather', 'wet']),
  'storm': (LucideIcons.cloudLightning, ['thunder', 'lightning', 'weather', 'tempest']),
  'snowfall': (LucideIcons.cloudSnow, ['snow', 'winter', 'weather', 'cold']),
  'tornado': (LucideIcons.tornado, ['cyclone', 'storm', 'wind', 'twister']),
  'rainbow': (LucideIcons.rainbow, ['color', 'prism', 'sky', 'hope']),
  'wind': (LucideIcons.wind, ['air', 'breeze', 'gale', 'gust']),
  'snowflake': (LucideIcons.snowflake, ['ice', 'cold', 'winter', 'frost']),
  'thermometer': (LucideIcons.thermometer, ['temperature', 'heat', 'cold', 'fever']),
  'umbrella': (LucideIcons.umbrella, ['rain', 'shelter', 'cover']),
  'droplet': (LucideIcons.droplet, ['water', 'blood', 'liquid', 'drop']),
  'droplets': (LucideIcons.droplets, ['water', 'rain', 'liquid']),
  'leaf': (LucideIcons.leaf, ['nature', 'plant', 'herb', 'druid']),
  'herb': (LucideIcons.leafyGreen, ['plant', 'ingredient', 'greens', 'nature']),
  'sprout': (LucideIcons.sprout, ['seedling', 'grow', 'plant', 'spring']),
  'flower': (LucideIcons.flower, ['bloom', 'petal', 'garden', 'nature']),
  'wheat': (LucideIcons.wheat, ['grain', 'farm', 'harvest', 'food']),
  // Treasure & trade
  'gem': (LucideIcons.gem, ['jewel', 'diamond', 'treasure', 'crystal', 'loot']),
  'diamond': (LucideIcons.diamond, ['jewel', 'gem', 'suit', 'rhombus']),
  'coins': (LucideIcons.coins, ['gold', 'money', 'currency', 'treasure', 'wealth']),
  'money': (LucideIcons.circleDollarSign, ['coin', 'currency', 'price', 'cost']),
  'crown': (LucideIcons.crown, ['king', 'queen', 'royal', 'ruler', 'noble']),
  'trophy': (LucideIcons.trophy, ['award', 'victory', 'prize', 'champion']),
  'medal': (LucideIcons.medal, ['award', 'honor', 'rank', 'decoration']),
  'award': (LucideIcons.award, ['ribbon', 'prize', 'honor', 'seal']),
  'gift': (LucideIcons.gift, ['present', 'reward', 'boon']),
  'ring': (LucideIcons.torus, ['band', 'jewelry', 'artifact', 'loop']),
  'key': (LucideIcons.key, ['unlock', 'access', 'secret', 'clue']),
  'keyround': (LucideIcons.keyRound, ['unlock', 'access', 'password']),
  'lock': (LucideIcons.lock, ['secure', 'locked', 'private', 'sealed']),
  'lockkeyhole': (LucideIcons.lockKeyhole, ['secure', 'keyhole', 'locked']),
  'scale': (LucideIcons.scale, ['balance', 'justice', 'weigh', 'law']),
  'gavel': (LucideIcons.gavel, ['judge', 'law', 'court', 'ruling', 'justice']),
  // Documents & knowledge
  'book': (LucideIcons.bookOpen, ['read', 'tome', 'lore', 'story', 'chapter']),
  'bookmarked': (LucideIcons.bookMarked, ['tome', 'bookmark', 'reference', 'grimoire']),
  'booktext': (LucideIcons.bookText, ['tome', 'text', 'chapter', 'read']),
  'scroll': (LucideIcons.scroll, ['parchment', 'document', 'spell', 'edict']),
  'scrolltext': (LucideIcons.scrollText, ['parchment', 'document', 'decree']),
  'notebook': (LucideIcons.notebook, ['journal', 'notes', 'log', 'diary']),
  'notebookpen': (LucideIcons.notebookPen, ['journal', 'write', 'notes', 'log']),
  'newspaper': (LucideIcons.newspaper, ['news', 'gazette', 'article', 'press']),
  'clipboard': (LucideIcons.clipboardList, ['list', 'checklist', 'tasks', 'inventory']),
  'pencil': (LucideIcons.pencil, ['write', 'edit', 'draft', 'note']),
  'pen': (LucideIcons.penTool, ['write', 'draw', 'design', 'quill']),
  'feather': (LucideIcons.feather, ['quill', 'write', 'plume', 'light']),
  'stamp': (LucideIcons.stamp, ['seal', 'approve', 'mark', 'official']),
  'letter': (LucideIcons.mailOpen, ['mail', 'message', 'envelope', 'correspondence']),
  'graduation': (LucideIcons.graduationCap, ['academy', 'scholar', 'learn', 'degree']),
  'telescope': (LucideIcons.telescope, ['observe', 'astronomy', 'scout', 'stars']),
  'microscope': (LucideIcons.microscope, ['research', 'study', 'lab', 'examine']),
  // Food & drink
  'beer': (LucideIcons.beer, ['ale', 'tavern', 'drink', 'pub', 'inn']),
  'wine': (LucideIcons.wine, ['drink', 'goblet', 'vintage', 'feast']),
  'martini': (LucideIcons.martini, ['cocktail', 'drink', 'bar', 'glass']),
  'coffee': (LucideIcons.coffee, ['drink', 'cup', 'brew', 'tea']),
  'utensils': (LucideIcons.utensils, ['food', 'meal', 'dine', 'eat', 'feast']),
  'cookingpot': (LucideIcons.cookingPot, ['stew', 'cauldron', 'cook', 'brew']),
  'soup': (LucideIcons.soup, ['bowl', 'meal', 'food', 'stew']),
  'drumstick': (LucideIcons.drumstick, ['meat', 'food', 'meal', 'rations']),
  'apple': (LucideIcons.apple, ['fruit', 'food', 'orchard']),
  'grape': (LucideIcons.grape, ['fruit', 'vine', 'wine', 'harvest']),
  'carrot': (LucideIcons.carrot, ['vegetable', 'food', 'farm']),
  'cake': (LucideIcons.cakeSlice, ['dessert', 'sweet', 'celebration', 'feast']),
  'candy': (LucideIcons.candy, ['sweet', 'treat', 'confection']),
  'milk': (LucideIcons.milk, ['dairy', 'drink', 'bottle']),
  // Medicine & status
  'pill': (LucideIcons.pill, ['medicine', 'drug', 'remedy', 'cure']),
  'bandage': (LucideIcons.bandage, ['heal', 'wound', 'injury', 'first aid']),
  'stethoscope': (LucideIcons.stethoscope, ['doctor', 'medic', 'health', 'examine']),
  'cross': (LucideIcons.cross, ['heal', 'medic', 'faith', 'holy']),
  'hazard': (LucideIcons.triangleAlert, ['warning', 'danger', 'caution', 'alert', 'trap']),
  'activity': (LucideIcons.activity, ['pulse', 'status', 'monitor', 'signal']),
  // Games & entertainment
  'dice': (LucideIcons.dice5, ['roll', 'random', 'chance', 'luck', 'gamble']),
  'dices': (LucideIcons.dices, ['roll', 'random', 'chance', 'gamble']),
  'puzzle': (LucideIcons.puzzle, ['riddle', 'mystery', 'piece', 'solve']),
  'gamepad': (LucideIcons.gamepad2, ['controller', 'video game', 'play']),
  'joystick': (LucideIcons.joystick, ['arcade', 'controller', 'play']),
  'spade': (LucideIcons.spade, ['suit', 'cards', 'gamble']),
  'club': (LucideIcons.club, ['suit', 'cards', 'gamble']),
  'music': (LucideIcons.music, ['song', 'bard', 'melody', 'tune']),
  'guitar': (LucideIcons.guitar, ['lute', 'bard', 'instrument', 'strings']),
  'drum': (LucideIcons.drum, ['percussion', 'beat', 'rhythm', 'instrument']),
  'piano': (LucideIcons.piano, ['keys', 'instrument', 'music']),
  'mic': (LucideIcons.mic, ['voice', 'sing', 'speak', 'perform']),
  'speaker': (LucideIcons.speaker, ['sound', 'audio', 'volume']),
  'radio': (LucideIcons.radio, ['broadcast', 'signal', 'comms', 'transmit']),
  'party': (LucideIcons.partyPopper, ['celebration', 'festival', 'event', 'feast']),
  'origami': (LucideIcons.origami, ['paper', 'fold', 'craft', 'crane']),
  // Light, time & misc
  'lamp': (LucideIcons.lamp, ['light', 'lantern', 'illuminate']),
  'lightbulb': (LucideIcons.lightbulb, ['idea', 'insight', 'invention', 'light']),
  'flashlight': (LucideIcons.flashlight, ['torch', 'light', 'beam', 'search']),
  'battery': (LucideIcons.battery, ['power', 'charge', 'energy']),
  'plug': (LucideIcons.plug, ['power', 'connect', 'socket', 'energy']),
  'clock': (LucideIcons.clock, ['time', 'hour', 'schedule', 'deadline']),
  'hourglass': (LucideIcons.hourglass, ['time', 'sand', 'countdown', 'wait']),
  'timer': (LucideIcons.timer, ['stopwatch', 'countdown', 'duration']),
  'alarm': (LucideIcons.alarmClock, ['wake', 'time', 'reminder', 'alert']),
  'calendar': (LucideIcons.calendar, ['date', 'schedule', 'session', 'event']),
  'bell': (LucideIcons.bell, ['alert', 'ring', 'notify', 'chime']),
  'bellring': (LucideIcons.bellRing, ['alert', 'ring', 'alarm', 'notify']),
  'flag': (LucideIcons.flag, ['banner', 'claim', 'faction', 'objective']),
  'help': (LucideIcons.handHelping, ['aid', 'assist', 'support', 'ally']),
  'hexagon': (LucideIcons.hexagon, ['hex', 'tile', 'grid', 'shape']),
  'settings': (LucideIcons.settings, ['gear', 'options', 'config']),
};

/// (emoji, search text: its group and keywords).
const List<(String, String)> campaignEmoji = [
  ('😀', 'faces grin happy smile'),
  ('😂', 'faces laugh tears joy'),
  ('😉', 'faces wink'),
  ('😍', 'faces love hearts adore'),
  ('😎', 'faces cool sunglasses'),
  ('🤔', 'faces think ponder hmm'),
  ('😐', 'faces neutral blank'),
  ('😴', 'faces sleep tired rest'),
  ('😢', 'faces cry sad tear'),
  ('😡', 'faces angry rage mad'),
  ('😱', 'faces scream fear shock'),
  ('🤢', 'faces sick poison nausea'),
  ('🤕', 'faces hurt injured wound'),
  ('🥶', 'faces cold freeze frost'),
  ('🥵', 'faces hot heat burn'),
  ('🤡', 'faces clown jester fool'),
  ('👻', 'faces ghost spirit undead'),
  ('💀', 'faces skull death dead'),
  ('☠️', 'faces skull crossbones poison danger'),
  ('👽', 'faces alien extraterrestrial'),
  ('🤖', 'faces robot construct automaton'),
  ('👹', 'faces ogre oni demon monster'),
  ('👺', 'faces goblin tengu monster'),
  ('😈', 'faces devil demon evil'),
  ('🎃', 'faces pumpkin halloween jack'),
  ('🧙', 'people wizard mage sorcerer'),
  ('🧝', 'people elf elven'),
  ('🧛', 'people vampire undead'),
  ('🧟', 'people zombie undead'),
  ('🧞', 'people genie djinn wish'),
  ('🧜', 'people merfolk mermaid siren'),
  ('🧚', 'people fairy fae pixie'),
  ('🦸', 'people hero superhero'),
  ('🦹', 'people villain antagonist'),
  ('👑', 'people crown king queen royal'),
  ('🤴', 'people prince royal noble'),
  ('👸', 'people princess royal noble'),
  ('🕵️', 'people detective spy investigate'),
  ('💂', 'people guard soldier sentry'),
  ('👷', 'people worker builder construction'),
  ('🧑‍🌾', 'people farmer peasant commoner'),
  ('🧑‍🍳', 'people cook chef innkeeper'),
  ('🧑‍⚕️', 'people healer medic doctor'),
  ('🧑‍🎓', 'people student scholar apprentice'),
  ('🧑‍🎤', 'people bard singer performer'),
  ('🥷', 'people ninja rogue assassin'),
  ('🧑‍🚀', 'people astronaut spacer scifi'),
  ('👥', 'people group party people'),
  ('🗣️', 'people speak talk voice npc'),
  ('🐉', 'creatures dragon wyrm'),
  ('🐲', 'creatures dragon face wyrm'),
  ('🦄', 'creatures unicorn horse magic'),
  ('🐺', 'creatures wolf beast hound'),
  ('🦊', 'creatures fox beast cunning'),
  ('🐻', 'creatures bear beast'),
  ('🦁', 'creatures lion beast pride'),
  ('🐯', 'creatures tiger beast'),
  ('🐍', 'creatures snake serpent venom'),
  ('🕷️', 'creatures spider arachnid web'),
  ('🦂', 'creatures scorpion venom desert'),
  ('🦇', 'creatures bat cave vampire'),
  ('🐀', 'creatures rat vermin rodent'),
  ('🐌', 'creatures snail slow'),
  ('🐙', 'creatures octopus kraken tentacle'),
  ('🦈', 'creatures shark sea predator'),
  ('🐋', 'creatures whale sea leviathan'),
  ('🐟', 'creatures fish sea river'),
  ('🦅', 'creatures eagle bird raptor'),
  ('🦉', 'creatures owl bird wisdom'),
  ('🐦‍⬛', 'creatures raven crow bird omen'),
  ('🐴', 'creatures horse mount steed'),
  ('🐐', 'creatures goat livestock'),
  ('🐄', 'creatures cow cattle livestock'),
  ('🐖', 'creatures pig boar livestock'),
  ('🐓', 'creatures rooster chicken farm'),
  ('🦌', 'creatures deer stag forest'),
  ('🐾', 'creatures paws tracks animal'),
  ('⚔️', 'combat swords battle combat war'),
  ('🗡️', 'combat dagger blade knife'),
  ('🛡️', 'combat shield defense guard'),
  ('🏹', 'combat bow arrow archer ranged'),
  ('🪓', 'combat axe chop weapon'),
  ('🔨', 'combat hammer smith craft'),
  ('⚒️', 'combat tools forge smith'),
  ('🔱', 'combat trident spear polearm'),
  ('🧨', 'combat explosive dynamite bomb'),
  ('💣', 'combat bomb explosive blast'),
  ('🔫', 'combat gun pistol firearm'),
  ('🎯', 'combat target bullseye goal quest'),
  ('💥', 'combat explosion impact boom'),
  ('🩸', 'combat blood wound bleed'),
  ('☢️', 'combat radiation hazard nuclear'),
  ('☣️', 'combat biohazard disease toxic'),
  ('⚠️', 'combat warning danger caution trap'),
  ('✨', 'magic sparkles magic enchant'),
  ('🔮', 'magic orb crystal divination scry'),
  ('🪄', 'magic wand magic spell'),
  ('🧪', 'magic potion flask alchemy'),
  ('⚗️', 'magic alembic alchemy brew'),
  ('🧿', 'magic amulet ward charm evil eye'),
  ('📿', 'magic beads prayer rosary holy'),
  ('🕯️', 'magic candle light ritual'),
  ('🔥', 'magic fire flame burn'),
  ('❄️', 'magic ice frost cold'),
  ('⚡', 'magic lightning bolt shock thunder'),
  ('🌊', 'magic water wave tide sea'),
  ('🌪️', 'magic tornado wind storm'),
  ('☄️', 'magic comet meteor falling star'),
  ('🌟', 'magic star glow shine'),
  ('🌙', 'magic moon night lunar'),
  ('☀️', 'magic sun day light'),
  ('🌈', 'magic rainbow prism color'),
  ('♾️', 'magic infinity eternal endless'),
  ('🕳️', 'magic hole pit void portal'),
  ('🏰', 'places castle keep fortress'),
  ('🏯', 'places castle pagoda japanese'),
  ('🗼', 'places tower spire'),
  ('⛪', 'places church temple chapel'),
  ('🕌', 'places mosque temple shrine'),
  ('🛕', 'places temple shrine hindu'),
  ('🏛️', 'places ruins classical temple senate'),
  ('🏚️', 'places ruin derelict abandoned house'),
  ('🏠', 'places house home dwelling'),
  ('🏪', 'places shop store market'),
  ('🏭', 'places factory industry workshop'),
  ('⛺', 'places tent camp shelter'),
  ('🌋', 'places volcano lava eruption'),
  ('🏔️', 'places mountain peak snow'),
  ('⛰️', 'places mountain hill peak'),
  ('🏕️', 'places campsite camp outdoors'),
  ('🏜️', 'places desert dune arid'),
  ('🏝️', 'places island tropical beach'),
  ('🌲', 'places tree pine forest'),
  ('🌳', 'places tree oak forest'),
  ('🌵', 'places cactus desert'),
  ('🍄', 'places mushroom fungus spore'),
  ('🗺️', 'places map atlas region'),
  ('📍', 'places pin location marker'),
  ('🚪', 'places door entrance passage'),
  ('🌉', 'places bridge crossing span'),
  ('⚓', 'places anchor harbor port'),
  ('⛵', 'places boat sail ship'),
  ('🚢', 'places ship vessel naval'),
  ('🚀', 'places rocket space scifi'),
  ('📜', 'objects scroll parchment document'),
  ('📖', 'objects book read tome lore'),
  ('📕', 'objects book tome grimoire'),
  ('📚', 'objects books library archive'),
  ('🗝️', 'objects key unlock secret'),
  ('🔑', 'objects key unlock access'),
  ('🔒', 'objects lock secure locked'),
  ('💰', 'objects gold money treasure loot'),
  ('🪙', 'objects coin currency gold'),
  ('💎', 'objects gem jewel diamond treasure'),
  ('👛', 'objects purse pouch coin'),
  ('🎒', 'objects backpack inventory gear'),
  ('🧰', 'objects toolbox tools kit'),
  ('⚙️', 'objects gear cog machine clockwork'),
  ('🔗', 'objects chain link bind'),
  ('⛓️', 'objects chains shackles prison bind'),
  ('🪤', 'objects trap snare ambush'),
  ('🧭', 'objects compass navigate direction'),
  ('🔭', 'objects telescope observe stars'),
  ('🔬', 'objects microscope research study'),
  ('⏳', 'objects hourglass time countdown'),
  ('⌛', 'objects hourglass time sand'),
  ('🕰️', 'objects clock time hour'),
  ('🔔', 'objects bell alert ring'),
  ('🏮', 'objects lantern light lamp'),
  ('🪑', 'objects chair seat furniture'),
  ('🛏️', 'objects bed rest sleep inn'),
  ('🚩', 'objects flag banner claim'),
  ('🎭', 'objects mask drama theatre disguise'),
  ('🎲', 'objects dice roll chance random'),
  ('🃏', 'objects card joker wild deck'),
  ('🎵', 'objects music note song bard'),
  ('🎻', 'objects violin fiddle instrument'),
  ('🪕', 'objects lute banjo instrument bard'),
  ('🥁', 'objects drum percussion beat'),
  ('📯', 'objects horn signal call herald'),
  ('✉️', 'objects letter mail message'),
  ('🪶', 'objects feather quill write'),
  ('✒️', 'objects pen quill write ink'),
  ('📝', 'objects note write memo'),
  ('🧾', 'objects receipt ledger record invoice'),
  ('🏆', 'objects trophy victory prize'),
  ('🎁', 'objects gift present reward'),
  ('💍', 'objects ring jewelry artifact'),
  ('👁️', 'objects eye watch sight scry'),
  ('🦴', 'objects bone skeleton remains'),
  ('🍖', 'objects meat food rations'),
  ('🍺', 'objects beer ale tavern drink'),
  ('🍷', 'objects wine drink goblet'),
  ('☕', 'objects coffee tea drink'),
  ('🍞', 'objects bread food rations'),
  ('🧀', 'objects cheese food'),
  ('🍎', 'objects apple fruit food'),
  ('🌿', 'objects herb plant ingredient'),
  ('🌹', 'objects rose flower romance'),
  ('❤️', 'objects heart love health'),
  ('⭐', 'objects star favorite important'),
  ('❓', 'objects question mystery unknown'),
  ('❗', 'objects exclamation important alert'),
];

/// The keys matching [query], in catalogue order: every word has to appear in
/// the key or its keywords, so "fire spell" narrows rather than widens.
List<String> searchIcons(String query) {
  final terms = _terms(query);
  return [
    for (final e in campaignIcons.entries)
      if (terms.every('${e.key} ${e.value.$2.join(' ')}'.contains)) e.key,
  ];
}

/// The emoji matching [query], the same way.
List<String> searchEmoji(String query) {
  final terms = _terms(query);
  return [
    for (final (char, text) in campaignEmoji)
      if (terms.every(text.contains)) char,
  ];
}

List<String> _terms(String query) =>
    query.toLowerCase().trim().split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

/// An icon value that is an emoji rather than a catalogue key: anything
/// beyond printable ASCII, so emoji the catalogue doesn't list still show.
bool isEmojiIcon(String? value) =>
    value != null && value.isNotEmpty && !RegExp(r'^[\x20-\x7e]*$').hasMatch(value);

/// The preset colours an icon can be tinted with, by their stored names.
const iconColorPresets = <String, Color>{
  'red': Color(0xFFE05252),
  'orange': Color(0xFFE08A3C),
  'gold': Color(0xFFD4A24C),
  'green': Color(0xFF5AA469),
  'teal': Color(0xFF3FA6A0),
  'blue': Color(0xFF5590D4),
  'purple': Color(0xFF9B72D0),
  'pink': Color(0xFFD472A8),
  'brown': Color(0xFFA1785A),
  'gray': Color(0xFF8A8F98),
};

const iconColorNames = <String, String>{
  'red': 'Red',
  'orange': 'Orange',
  'gold': 'Gold',
  'green': 'Green',
  'teal': 'Teal',
  'blue': 'Blue',
  'purple': 'Purple',
  'pink': 'Pink',
  'brown': 'Brown',
  'gray': 'Grey',
};

/// A stored colour: a preset's name or `#rrggbb`. Null for none, or one the
/// app can't read.
Color? resolveIconColor(String? value) {
  final v = (value ?? '').trim().toLowerCase();
  if (iconColorPresets.containsKey(v)) return iconColorPresets[v];
  if (RegExp(r'^#[0-9a-f]{6}$').hasMatch(v)) {
    return Color(int.parse('ff${v.substring(1)}', radix: 16));
  }
  return null;
}

/// A stored icon: an emoji, a catalogue icon, or [fallback] when there is
/// none or the key is unknown.
class CampaignIcon extends StatelessWidget {
  const CampaignIcon(this.name, {super.key, this.color, this.fallback, this.size = 16});

  final String? name;
  final String? color;
  final IconData? fallback;
  final double size;

  @override
  Widget build(BuildContext context) {
    final value = name;
    if (isEmojiIcon(value)) {
      return SizedBox(
        width: size + 2,
        height: size + 2,
        child: Center(
          child: Text(value!, style: TextStyle(fontSize: size * 0.95, height: 1)),
        ),
      );
    }
    final icon = campaignIcons[value]?.$1 ?? fallback;
    if (icon == null) return SizedBox(width: size, height: size);
    return Icon(icon, size: size, color: resolveIconColor(color));
  }
}

/// What the icon picker answers: the icon and its colour, `''` for none.
typedef IconChoice = ({String icon, String color});

/// Picks an icon from the catalogue or the emoji, and a colour.
Future<IconChoice?> pickIcon(BuildContext context, {String? icon, String? color}) =>
    showDialog<IconChoice>(
      context: context,
      builder: (_) => _IconPicker(icon: icon ?? '', color: color ?? ''),
    );

class _IconPicker extends StatefulWidget {
  const _IconPicker({required this.icon, required this.color});

  final String icon;
  final String color;

  @override
  State<_IconPicker> createState() => _IconPickerState();
}

class _IconPickerState extends State<_IconPicker> {
  late bool _emoji = isEmojiIcon(widget.icon);
  late String _color = widget.color;
  String _query = '';

  void _choose(String icon) => Navigator.pop(context, (icon: icon, color: _color));

  @override
  Widget build(BuildContext context) {
    final tint = resolveIconColor(_color);
    final results = _emoji ? searchEmoji(_query) : searchIcons(_query);
    return AlertDialog(
      key: const Key('icon-picker'),
      title: const Text('Choose an icon'),
      content: SizedBox(
        width: 420,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Icons')),
                    ButtonSegment(value: true, label: Text('Emoji')),
                  ],
                  selected: {_emoji},
                  onSelectionChanged: (s) => setState(() => _emoji = s.first),
                  showSelectedIcon: false,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('icon-search'),
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: 'Search icons…',
                      isDense: true,
                      prefixIcon: Icon(Icons.search, size: 18),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: results.isEmpty
                  ? const Center(
                      child: Text(
                        'No matching icons',
                        style: TextStyle(color: GrimoireColors.textMuted),
                      ),
                    )
                  : GridView.extent(
                      maxCrossAxisExtent: 40,
                      mainAxisSpacing: 4,
                      crossAxisSpacing: 4,
                      children: [
                        for (final r in results)
                          Tooltip(
                            message: r,
                            waitDuration: const Duration(milliseconds: 500),
                            child: InkWell(
                              key: Key('icon-$r'),
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => _choose(r),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: r == widget.icon
                                        ? GrimoireColors.accent
                                        : Colors.transparent,
                                  ),
                                ),
                                child: Center(
                                  child: _emoji
                                      ? Text(r, style: const TextStyle(fontSize: 20, height: 1))
                                      : Icon(campaignIcons[r]!.$1, size: 20, color: tint),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
            const Divider(),
            const Text(
              'COLOUR',
              style: TextStyle(
                fontSize: 10,
                letterSpacing: 0.6,
                fontWeight: FontWeight.w600,
                color: GrimoireColors.textMuted,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _Swatch(
                  key: const Key('color-default'),
                  label: 'Default colour',
                  selected: _color.isEmpty,
                  onTap: () => setState(() => _color = ''),
                ),
                for (final e in iconColorPresets.entries)
                  _Swatch(
                    key: Key('color-${e.key}'),
                    label: iconColorNames[e.key]!,
                    color: e.value,
                    selected: _color == e.key,
                    onTap: () => setState(() => _color = e.key),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('icon-none'),
          onPressed: () => _choose(''),
          child: const Text('No icon'),
        ),
        if (_color != widget.color && widget.icon.isNotEmpty)
          TextButton(
            key: const Key('icon-keep'),
            onPressed: () => _choose(widget.icon),
            child: const Text('Keep this icon'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    super.key,
    required this.label,
    this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color ?? Colors.transparent,
            border: Border.all(
              color: selected ? GrimoireColors.text : GrimoireColors.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: color == null
              ? const Icon(Icons.block, size: 12, color: GrimoireColors.textMuted)
              : null,
        ),
      ),
    ),
  );
}
