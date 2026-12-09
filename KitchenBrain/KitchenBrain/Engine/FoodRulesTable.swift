import Foundation

/// The phrase table, one phrase per line: "phrase | allergen raw values | tag raw values" (space separated).
/// Spec (g3), copied verbatim: exactly 788 lines. `FoodRules` parses it once.
enum FoodRulesTable {
    static let text: String = """
    milk | milk |
    buttermilk | milk |
    butter | milk |
    cream | milk |
    half and half | milk |
    creme fraiche | milk |
    cheese | milk |
    cheddar | milk |
    mozzarella | milk |
    parmesan | milk |
    parmigiano | milk |
    pecorino | milk |
    ricotta | milk |
    feta | milk |
    gouda | milk |
    brie | milk |
    camembert | milk |
    gruyere | milk |
    emmental | milk |
    provolone | milk |
    mascarpone | milk |
    paneer | milk |
    halloumi | milk |
    cotija | milk |
    queso | milk |
    manchego | milk |
    asiago | milk |
    fontina | milk |
    burrata | milk |
    monterey jack | milk |
    colby | milk |
    labneh | milk |
    ghee | milk |
    yogurt | milk |
    yoghurt | milk |
    kefir | milk |
    whey | milk |
    casein | milk |
    curd | milk |
    ice cream | milk |
    custard | milk egg |
    bechamel | milk wheatGluten |
    alfredo | milk |
    dulce de leche | milk |
    crema | milk |
    raita | milk |
    tzatziki | milk |
    naan | milk wheatGluten |
    brioche | milk egg wheatGluten |
    ranch | milk egg |
    caesar dressing | milk egg fish |
    pesto | milk treeNut |
    cream cheese | milk |
    skyr | milk |
    quark | milk |
    chhena | milk |
    khoa | milk |
    khoya | milk |
    malai | milk |
    lassi | milk |
    granola | wheatGluten |
    muesli | wheatGluten |
    oat | wheatGluten |
    oatmeal | wheatGluten |
    english muffin | wheatGluten |
    muffin | wheatGluten egg milk |
    cannoli | wheatGluten egg milk |
    malloreddus | wheatGluten |
    fuchka | wheatGluten |
    puri | wheatGluten |
    pani puri | wheatGluten |
    golgappa | wheatGluten |
    wonton wrapper | wheatGluten egg |
    dumpling wrapper | wheatGluten egg |
    siu mai | wheatGluten egg |
    shumai | wheatGluten egg |
    chunjang | soy wheatGluten |
    black bean paste | soy |
    curry paste | shellfish | spicy
    panang | shellfish | spicy
    laksa | fish shellfish | spicy
    dijon |  | alcohol
    muscadet |  | alcohol
    seafood seasoning |  |
    old bay |  |
    crab roe | shellfish |
    cake flour | wheatGluten |
    fish cake | fish wheatGluten |
    crab cake | shellfish wheatGluten egg |
    palm nut |  |
    palm nut cream |  |
    corn nut |  |
    macadamia nut | treeNut |
    cashew nut | treeNut |
    pistachio nut | treeNut |
    tiger nut |  |
    kola nut |  |
    ginkgo nut |  |
    bun bo hue |  |
    chickpea noodle |  |
    oat milk | wheatGluten |
    oat flour | wheatGluten |
    bocconcini | milk |
    stracciatella | milk |
    taleggio | milk |
    gorgonzola | milk |
    roquefort | milk |
    stilton | milk |
    comte | milk |
    raclette | milk |
    jarlsberg | milk |
    havarti | milk |
    muenster | milk |
    mizithra | milk |
    kasseri | milk |
    kefalotyri | milk |
    graviera | milk |
    oaxaca | milk |
    chihuahua | milk |
    requeson | milk |
    cuajada | milk |
    smetana | milk |
    tvorog | milk |
    bryndza | milk |
    kashkaval | milk |
    sirene | milk |
    akkawi | milk |
    nabulsi | milk |
    kashk | milk |
    doogh | milk |
    ayran | milk |
    dahi | milk |
    curd rice | milk |
    milk chocolate | milk |
    coconut milk |  |
    coconut cream |  |
    coconut yogurt |  |
    coconut butter |  |
    almond milk | treeNut |
    cashew milk | treeNut |
    rice milk |  |
    soy milk | soy |
    soy yogurt | soy |
    peanut butter | peanut |
    almond butter | treeNut |
    cashew butter | treeNut |
    nut butter | treeNut peanut |
    sunflower butter |  |
    apple butter |  |
    cocoa butter |  |
    shea butter |  |
    butter bean |  |
    butter lettuce |  |
    cream of tartar |  |
    cream soda |  |
    lemon curd | milk egg |
    bean curd | soy |
    milk thistle |  |
    egg | egg |
    mayonnaise | egg |
    mayo | egg |
    aioli | egg |
    meringue | egg |
    hollandaise | egg milk |
    bearnaise | egg milk |
    challah | egg wheatGluten |
    egg noodle | egg wheatGluten |
    frittata | egg |
    omelet | egg |
    omelette | egg |
    quiche | egg milk wheatGluten |
    eggnog | egg milk |
    tamago | egg |
    peanut | peanut |
    groundnut | peanut |
    satay | peanut |
    mixed nut | peanut treeNut |
    nut | treeNut peanut |
    almond | treeNut |
    cashew | treeNut |
    walnut | treeNut |
    pecan | treeNut |
    pistachio | treeNut |
    hazelnut | treeNut |
    filbert | treeNut |
    macadamia | treeNut |
    brazil nut | treeNut |
    pine nut | treeNut |
    pignoli | treeNut |
    chestnut | treeNut |
    praline | treeNut |
    marzipan | treeNut |
    frangipane | treeNut egg milk wheatGluten |
    nutella | treeNut milk |
    gianduja | treeNut |
    amaretto | treeNut | alcohol
    amaretti | treeNut |
    water chestnut |  |
    chestnut mushroom |  | mushrooms
    candlenut | treeNut |
    kukui nut | treeNut |
    fish | fish |
    salmon | fish |
    tuna | fish |
    cod | fish |
    tilapia | fish |
    halibut | fish |
    haddock | fish |
    trout | fish |
    sardine | fish |
    anchovy | fish |
    mackerel | fish |
    herring | fish |
    sea bass | fish |
    bass | fish |
    snapper | fish |
    mahi mahi | fish |
    pollock | fish |
    sole | fish |
    flounder | fish |
    branzino | fish |
    carp | fish |
    perch | fish |
    lox | fish |
    fish sauce | fish |
    worcestershire | fish |
    bonito | fish |
    dashi | fish |
    katsuobushi | fish |
    nam pla | fish |
    caviar | fish | nonKosherFish
    roe | fish |
    surimi | fish |
    imitation crab | fish shellfish |
    catfish | fish | nonKosherFish
    eel | fish | nonKosherFish
    unagi | fish | nonKosherFish
    shark | fish | nonKosherFish
    sturgeon | fish | nonKosherFish
    monkfish | fish | nonKosherFish
    furikake | fish sesame |
    kimchi | fish shellfish | spicy
    bagoong | fish shellfish |
    colatura | fish |
    bacalao | fish |
    bacalhau | fish |
    salt cod | fish |
    baccala | fish |
    hake | fish |
    pompano | fish |
    grouper | fish |
    tilefish | fish |
    barramundi | fish |
    pangasius | fish |
    swai | fish |
    whitefish | fish |
    pike | fish |
    smelt | fish |
    sprat | fish |
    kipper | fish |
    pilchard | fish |
    bream | fish |
    turbot | fish |
    dory | fish |
    mullet | fish |
    milkfish | fish |
    bangus | fish |
    tinapa | fish |
    dried fish | fish |
    bottarga | fish |
    taramasalata | fish |
    gefilte | fish |
    fish stock | fish |
    ikan bilis | fish |
    belacan | shellfish |
    terasi | shellfish |
    trassi | shellfish |
    tuna steak | fish |
    salmon steak | fish |
    fish steak | fish |
    shellfish | shellfish |
    shrimp | shellfish |
    prawn | shellfish |
    crab | shellfish |
    crabmeat | shellfish |
    lobster | shellfish |
    crawfish | shellfish |
    crayfish | shellfish |
    langoustine | shellfish |
    scallop | shellfish |
    clam | shellfish |
    mussel | shellfish |
    oyster | shellfish |
    squid | shellfish |
    calamari | shellfish |
    octopus | shellfish |
    cuttlefish | shellfish |
    escargot | shellfish |
    snail | shellfish |
    conch | shellfish |
    abalone | shellfish |
    sea urchin | shellfish |
    uni | shellfish |
    oyster sauce | shellfish |
    shrimp paste | shellfish |
    xo sauce | shellfish fish |
    seafood | fish shellfish |
    cockle | shellfish |
    whelk | shellfish |
    periwinkle | shellfish |
    krill | shellfish |
    oyster mushroom |  | mushrooms
    crab apple |  |
    lobster mushroom |  | mushrooms
    wheat | wheatGluten |
    flour | wheatGluten |
    bread | wheatGluten |
    breadcrumb | wheatGluten |
    panko | wheatGluten |
    pasta | wheatGluten |
    spaghetti | wheatGluten |
    spaghettini | wheatGluten |
    linguine | wheatGluten |
    fettuccine | wheatGluten |
    tagliatelle | wheatGluten |
    pappardelle | wheatGluten |
    penne | wheatGluten |
    rigatoni | wheatGluten |
    macaroni | wheatGluten |
    lasagna | wheatGluten |
    lasagne | wheatGluten |
    orzo | wheatGluten |
    couscous | wheatGluten |
    bulgur | wheatGluten |
    bulgar | wheatGluten |
    freekeh | wheatGluten |
    farro | wheatGluten |
    barley | wheatGluten |
    rye | wheatGluten |
    spelt | wheatGluten |
    semolina | wheatGluten |
    durum | wheatGluten |
    seitan | wheatGluten |
    noodle | wheatGluten |
    udon | wheatGluten |
    ramen | wheatGluten |
    soba | wheatGluten |
    lo mein | wheatGluten |
    tortilla | wheatGluten |
    pita | wheatGluten |
    flatbread | wheatGluten |
    roti | wheatGluten |
    chapati | wheatGluten |
    paratha | wheatGluten |
    bun | wheatGluten |
    roll | wheatGluten |
    croissant | wheatGluten |
    bagel | wheatGluten |
    baguette | wheatGluten |
    cracker | wheatGluten |
    crouton | wheatGluten |
    dumpling | wheatGluten |
    wonton | wheatGluten |
    gyoza | wheatGluten |
    phyllo | wheatGluten |
    filo | wheatGluten |
    fillo | wheatGluten |
    puff pastry | wheatGluten |
    pastry | wheatGluten |
    pie crust | wheatGluten |
    dough | wheatGluten |
    beer | wheatGluten | alcohol
    malt | wheatGluten |
    soy sauce | soy wheatGluten |
    shoyu | soy wheatGluten |
    teriyaki | soy wheatGluten |
    hoisin | soy wheatGluten |
    matzo | wheatGluten |
    matzah | wheatGluten |
    gnocchi | wheatGluten egg |
    biscuit | wheatGluten milk |
    tempura | wheatGluten egg |
    roux | wheatGluten milk |
    graham cracker | wheatGluten |
    cake | wheatGluten egg milk |
    cookie | wheatGluten egg milk |
    ponzu | soy wheatGluten fish |
    kecap manis | soy wheatGluten |
    vermicelli | wheatGluten |
    fregola | wheatGluten |
    ditalini | wheatGluten |
    orecchiette | wheatGluten |
    farfalle | wheatGluten |
    fusilli | wheatGluten |
    rotini | wheatGluten |
    ziti | wheatGluten |
    tortellini | wheatGluten egg milk |
    ravioli | wheatGluten egg |
    bucatini | wheatGluten |
    cavatappi | wheatGluten |
    gemelli | wheatGluten |
    conchiglie | wheatGluten |
    pastina | wheatGluten |
    egg roll wrapper | wheatGluten egg |
    spring roll wrapper | wheatGluten |
    injera | wheatGluten |
    lavash | wheatGluten |
    focaccia | wheatGluten |
    ciabatta | wheatGluten |
    sourdough | wheatGluten |
    pizza | wheatGluten |
    empanada | wheatGluten |
    knish | wheatGluten |
    pierogi | wheatGluten |
    pelmeni | wheatGluten |
    varenyky | wheatGluten |
    khinkali | wheatGluten |
    mantu | wheatGluten |
    manti | wheatGluten |
    bao | wheatGluten |
    mantou | wheatGluten |
    taco shell | wheatGluten |
    graham | wheatGluten |
    wheat berry | wheatGluten |
    kamut | wheatGluten |
    rice flour |  |
    glutinous rice flour |  |
    almond flour | treeNut |
    coconut flour |  |
    chickpea flour |  |
    gram flour |  |
    besan |  |
    corn flour |  |
    tapioca flour |  |
    potato flour |  |
    buckwheat flour |  |
    cassava flour |  |
    masa |  |
    masa harina |  |
    rice noodle |  |
    rice vermicelli |  |
    glass noodle |  |
    cellophane noodle |  |
    bean thread noodle |  |
    shirataki noodle |  |
    kelp noodle |  |
    zucchini noodle |  |
    sweet potato noodle |  |
    mung bean noodle |  |
    rice paper |  |
    corn tortilla |  |
    tamari | soy |
    coconut aminos |  |
    root beer |  |
    ginger beer |  |
    rice cake |  |
    corn bread | wheatGluten milk egg |
    cornbread | wheatGluten milk egg |
    bread and butter pickle |  |
    soy | soy |
    soya | soy |
    soybean | soy |
    tofu | soy |
    tempeh | soy |
    edamame | soy |
    miso | soy |
    natto | soy |
    yuba | soy |
    textured vegetable protein | soy |
    tvp | soy |
    black bean sauce | soy |
    doenjang | soy wheatGluten |
    gochujang | soy wheatGluten | spicy
    doubanjiang | soy wheatGluten | spicy
    douchi | soy |
    fermented black bean | soy |
    tauco | soy |
    sesame | sesame |
    tahini | sesame |
    halva | sesame |
    halvah | sesame |
    hummus | sesame |
    baba ganoush | sesame |
    baba ghanoush | sesame |
    zaatar | sesame |
    gomasio | sesame |
    benne | sesame |
    dukkah | sesame treeNut |
    shichimi | sesame | spicy
    beef |  | beef
    steak |  | beef
    brisket |  | beef
    chuck |  | beef
    sirloin |  | beef
    ribeye |  | beef
    flank |  | beef
    short rib |  | beef
    oxtail |  | beef
    veal |  | beef
    pastrami |  | beef
    bresaola |  | beef
    carne asada |  | beef
    hamburger |  | beef
    suet |  | beef
    tallow |  | beef
    bone marrow |  | beef
    tri tip |  | beef
    tenderloin |  | otherMeat
    beef tomato |  |
    hamburger bun | wheatGluten |
    cauliflower steak |  |
    portobello steak |  | mushrooms
    cube steak |  | beef
    ham steak |  | pork
    lamb |  | lamb
    mutton |  | lamb
    goat |  | lamb
    merguez |  | lamb beef
    lamb lettuce |  |
    goat cheese | milk |
    goat milk | milk |
    pork |  | pork
    bacon |  | pork
    ham |  | pork
    prosciutto |  | pork
    pancetta |  | pork
    guanciale |  | pork
    lard |  | pork
    lardon |  | pork
    chorizo |  | pork
    salami |  | pork
    pepperoni |  | pork
    sausage |  | pork
    kielbasa |  | pork
    andouille |  | pork
    bratwurst |  | pork
    hot dog |  | pork
    spare rib |  | pork
    baby back rib |  | pork
    carnitas |  | pork
    char siu |  | pork
    mortadella |  | pork
    speck |  | pork
    jamon |  | pork
    capicola |  | pork
    coppa |  | pork
    nduja |  | pork
    chicharron |  | pork
    crackling |  | pork
    longganisa |  | pork
    lap cheong |  | pork
    chinese sausage |  | pork
    morcilla |  | pork
    blood sausage |  | pork
    boudin |  | pork
    tasso |  | pork
    serrano ham |  | pork
    gelatin |  | gelatin
    gelatine |  | gelatin
    marshmallow |  | gelatin
    jello |  | gelatin
    turkey bacon |  | poultry
    chicken sausage |  | poultry
    turkey sausage |  | poultry
    beef sausage |  | beef
    lamb sausage |  | lamb
    turkey ham |  | poultry
    beef hot dog |  | beef
    chicken chorizo |  | poultry
    soy chorizo | soy |
    veggie sausage |  |
    vegetarian sausage |  |
    plant based sausage |  |
    chicken |  | poultry
    turkey |  | poultry
    duck |  | poultry
    goose |  | poultry
    quail |  | poultry
    cornish hen |  | poultry
    hen |  | poultry
    schmaltz |  | poultry
    chicken of the wood |  | mushrooms
    hen of the wood |  | mushrooms
    duck sauce |  |
    mock duck | wheatGluten |
    quail egg | egg |
    duck egg | egg |
    venison |  | gameMeat
    bison |  | gameMeat
    elk |  | gameMeat
    rabbit |  | gameMeat
    wild boar |  | pork gameMeat
    meat |  | otherMeat
    ground meat |  | otherMeat
    meatball |  | otherMeat
    mince |  | otherMeat
    bone broth |  | meatStock
    liver |  | otherMeat
    broth |  | meatStock
    stock |  | meatStock
    bouillon |  | meatStock
    vegetable broth |  |
    vegetable stock |  |
    veggie broth |  |
    veggie stock |  |
    vegetable bouillon |  |
    mushroom broth |  | mushrooms
    mushroom stock |  | mushrooms
    kidney bean |  |
    mincemeat |  |
    meat tenderizer |  |
    dashi stock | fish |
    kombu dashi |  |
    seaweed stock |  |
    corn stock |  |
    chicken broth |  | meatStock poultry
    chicken stock |  | meatStock poultry
    beef broth |  | meatStock redMeatStock beef
    beef stock |  | meatStock redMeatStock beef
    wine |  | alcohol
    red wine |  | alcohol
    white wine |  | alcohol
    rice wine |  | alcohol
    shaoxing | wheatGluten | alcohol
    marsala |  | alcohol
    sherry |  | alcohol
    port |  | alcohol
    madeira |  | alcohol
    vermouth |  | alcohol
    sake |  | alcohol
    mirin |  | alcohol
    ale |  | alcohol
    lager |  | alcohol
    stout |  | alcohol
    rum |  | alcohol
    brandy |  | alcohol
    cognac |  | alcohol
    vodka |  | alcohol
    gin |  | alcohol
    tequila |  | alcohol
    mezcal |  | alcohol
    whiskey |  | alcohol
    whisky |  | alcohol
    bourbon |  | alcohol
    liqueur |  | alcohol
    kahlua |  | alcohol
    grand marnier |  | alcohol
    triple sec |  | alcohol
    hard cider |  | alcohol
    calvados |  | alcohol
    soju |  | alcohol
    makgeolli |  | alcohol
    pisco |  | alcohol
    cachaca |  | alcohol
    ouzo |  | alcohol
    raki |  | alcohol
    arak |  | alcohol
    prosecco |  | alcohol
    champagne |  | alcohol
    cava |  | alcohol
    wine vinegar |  |
    red wine vinegar |  |
    white wine vinegar |  |
    rice wine vinegar |  |
    sherry vinegar |  |
    champagne vinegar |  |
    malt vinegar | wheatGluten |
    ginger ale |  |
    non alcoholic |  |
    port wine |  | alcohol
    cooking wine |  | alcohol
    mirin style |  | alcohol
    honey |  | honey
    honeydew |  |
    honey mango |  |
    chili |  | spicy
    chile |  | spicy
    chilli |  | spicy
    jalapeno |  | spicy
    serrano |  | spicy
    habanero |  | spicy
    cayenne |  | spicy
    sriracha |  | spicy
    gochugaru |  | spicy
    harissa |  | spicy
    sambal |  | spicy
    chipotle |  | spicy
    hot sauce |  | spicy
    red pepper flake |  | spicy
    crushed red pepper |  | spicy
    bird eye |  | spicy
    scotch bonnet |  | spicy
    ghost pepper |  | spicy
    berbere |  | spicy
    piri piri |  | spicy
    peri peri |  | spicy
    chili crisp |  | spicy
    chili oil |  | spicy
    red curry |  | spicy
    green curry |  | spicy
    wasabi |  | spicy
    buffalo sauce |  | spicy
    aleppo |  | spicy
    arbol |  | spicy
    guajillo |  |
    ancho |  |
    pasilla |  |
    thai chili |  | spicy
    chili powder |  | spicy
    sweet chili sauce |  | spicy
    chile relleno |  | spicy
    chili bean |  | spicy
    mushroom |  | mushrooms
    shiitake |  | mushrooms
    portobello |  | mushrooms
    portabella |  | mushrooms
    cremini |  | mushrooms
    crimini |  | mushrooms
    porcini |  | mushrooms
    chanterelle |  | mushrooms
    enoki |  | mushrooms
    maitake |  | mushrooms
    morel |  | mushrooms
    truffle |  | mushrooms
    chocolate truffle |  |
    wood ear |  | mushrooms
    onion |  | onions
    shallot |  | onions
    scallion |  | onions
    green onion |  | onions
    spring onion |  | onions
    onion powder |  | onions
    cilantro |  | cilantro
    fresh coriander |  | cilantro
    coriander leaf |  | cilantro
    olive |  | olives
    kalamata |  | olives
    tapenade |  | olives
    olive oil |  |
    extra virgin olive oil |  |
    olive oil spray |  |
    chicken bouillon |  | meatStock poultry
    beef bouillon |  | meatStock redMeatStock beef
    veal stock |  | meatStock redMeatStock beef
    lamb stock |  | meatStock redMeatStock lamb
    pork stock |  | meatStock pork
    turkey stock |  | meatStock poultry
    ham stock |  | meatStock pork
    seafood stock | fish shellfish |
    shrimp stock | shellfish |
    fish broth | fish |
    clam juice | shellfish |
    swordfish | fish | nonKosherFish
    swordfish steak | fish | nonKosherFish
    skate | fish | nonKosherFish
    agar |  |
    agar agar |  |
    vegetable gelatin |  |
    creamer | milk |
    coffee creamer | milk |
    whipped topping | milk |
    caseinate | milk |
    sodium caseinate | milk |
    asafoetida | wheatGluten |
    hing | wheatGluten |
    doughnut | wheatGluten egg milk |
    donut | wheatGluten egg milk |
    gomashio | sesame |
    shaoxing wine | wheatGluten | alcohol
    turkey broth |  | meatStock poultry
    spicy |  | spicy
    alcohol |  | alcohol
    poultry |  | poultry
    poultry seasoning |  |
    crab meat | shellfish |
    lobster meat | shellfish |
    conch meat | shellfish |
    crawfish tail meat | shellfish |
    coconut meat |  |
    texas caviar |  |
    cowboy caviar |  |
    eggplant caviar |  |
    honey or ataulfo mango |  |
    steak sauce |  |
    hot dog bun | wheatGluten |
    beef bacon |  | beef
    tempeh bacon | soy |
    chicken fried steak |  | beef
    """
}
