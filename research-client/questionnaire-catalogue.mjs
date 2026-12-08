const question = (code, text, responseType, options = {}) => {
  const sensitive = options.sensitive === true;
  return {
    code, text, responseType, required: false, sensitive,
    sensitivityReason: options.sensitivityReason ?? null,
    allowPreferNotToAnswer: true,
    storageClassification: options.storageClassification ?? (sensitive ? "sensitive_encrypted" : "protected_encrypted"),
    options: [], rules: [], ...options
  };
};

const questionnaire = (code, title, purpose, questions, options = {}) => ({
  code, title, category: "community", purpose,
  activation: "requires_study_approval",
  consentSummary: "Participation is voluntary. The interviewer must explain the study purpose, the use of answers, privacy protections and the right to skip questions or stop.",
  questions, ...options
});

export const RESEARCH_QUESTIONNAIRE_CATALOGUE = [
  questionnaire("HOUSEHOLD_PROFILE", "Household Profile", "Describe household composition and basic living circumstances without collecting names or identity numbers.", [
    question("HOUSEHOLD_SIZE", "How many people usually live in this household?", "integer", { validationRules: { min: 1, max: 40 } }),
    question("AGE_UNDER_5_COUNT", "How many household members are under 5 years old?", "integer", { validationRules: { min: 0, max: 40 } }),
    question("AGE_5_TO_17_COUNT", "How many household members are 5 to 17 years old?", "integer", { validationRules: { min: 0, max: 40 } }),
    question("AGE_18_TO_35_COUNT", "How many household members are 18 to 35 years old?", "integer", { validationRules: { min: 0, max: 40 } }),
    question("AGE_36_TO_60_COUNT", "How many household members are 36 to 60 years old?", "integer", { validationRules: { min: 0, max: 40 } }),
    question("AGE_60_PLUS_COUNT", "How many household members are over 60 years old?", "integer", { validationRules: { min: 0, max: 40 } }),
    question("RESIDENCE_DURATION", "How long has this household lived in this community?", "single_choice", { options: ["under_1_year", "1_to_5_years", "6_to_10_years", "over_10_years"] }),
    question("HOUSEHOLD_ACCESS_NEEDS", "Are there any general access needs that community services should consider?", "multiple_choice", {
      sensitive: true,
      sensitivityReason: "Responses may reveal disability or health-related access needs; collect only with specific consent and restricted access.",
      options: ["mobility_access", "communication_access", "care_support", "none_reported"]
    })
  ]),
  questionnaire("WATER_SANITATION", "Water Supply & Sanitation", "Understand household water access, reliability, affordability and sanitation conditions.", [
    question("MAIN_WATER_SOURCE", "What is the household's main drinking-water source?", "single_choice", { options: ["borehole", "protected_well", "unprotected_well", "piped_supply", "surface_water", "vendor", "other"] }),
    question("WATER_RELIABILITY", "How reliable is this source across the year?", "single_choice", { options: ["reliable", "seasonal_shortage", "frequent_breakdown", "unavailable_often", "unsure"] }),
    question("WATER_COLLECTION_TIME", "About how long does a usual water-collection trip take, including return?", "integer", { validationRules: { min: 0, max: 600 }, helpText: "Minutes; estimate only." }),
    question("SANITATION_TYPE", "What type of sanitation facility is usually available to the household?", "single_choice", { options: ["private_latrine", "shared_latrine", "septic", "none", "other", "prefer_not_to_say"] })
  ]),
  questionnaire("HOUSING_CONSTRUCTION", "Housing & Construction", "Describe housing conditions, construction materials, maintenance needs and local building skills.", [
    question("DWELLING_TYPE", "What is the main type of dwelling?", "single_choice", { options: ["permanent_house", "semi_permanent", "temporary_shelter", "other"] }),
    question("MAIN_WALL_MATERIAL", "What is the main wall material?", "single_choice", { options: ["cement_block", "mud_brick", "burnt_brick", "wood", "metal_sheet", "mixed", "other"] }),
    question("HOUSING_REPAIR_NEED", "What housing repairs or improvements are most needed?", "multiple_choice", { options: ["roof", "walls", "floor", "drainage", "ventilation", "accessibility", "none", "other"] }),
    question("CONSTRUCTION_SKILL_ACCESS", "Are local construction skills and services readily available?", "single_choice", { options: ["yes", "partly", "no", "unsure"] })
  ]),
  questionnaire("LIVELIHOODS_OCCUPATIONS", "Livelihoods & Occupations", "Understand the community's work, skills, seasonal livelihoods and training priorities.", [
    question("PRIMARY_OCCUPATION", "Which occupation or livelihood best describes your main work?", "single_choice", { options: ["mason", "farmer", "trader", "teacher", "health_worker", "carpenter", "mechanic", "fisher", "transport_worker", "student", "unemployed", "other"] }),
    question("WORK_FREQUENCY", "How regularly is this work available?", "single_choice", { options: ["daily", "weekly", "seasonal", "occasional", "currently_not_working"] }),
    question("SKILLS_TRAINING_NEED", "Which skills or training would help improve this livelihood?", "long_text"),
    question("SECONDARY_LIVELIHOOD", "Do you have another source of livelihood?", "short_text")
  ], {
    adaptiveBranches: [
      { when: { question: "PRIMARY_OCCUPATION", operator: "equals", value: "mason" }, show: ["MASON_WORK_TYPE", "MASON_TRAINING", "MASON_MATERIALS", "MASON_TOOLS", "MASON_SAFETY", "MASON_DEMAND"] },
      { when: { question: "PRIMARY_OCCUPATION", operator: "equals", value: "farmer" }, show: ["FARM_CROPS", "FARM_LAND_ACCESS", "FARM_WATER_ACCESS", "FARM_INPUTS"] },
      { when: { question: "PRIMARY_OCCUPATION", operator: "equals", value: "trader" }, show: ["TRADE_GOODS", "TRADE_MARKET_ACCESS", "TRADE_STORAGE"] },
      { when: { question: "PRIMARY_OCCUPATION", operator: "equals", value: "teacher" }, show: ["TEACHING_LEVEL", "TEACHING_RESOURCES"] },
      { when: { question: "PRIMARY_OCCUPATION", operator: "equals", value: "health_worker" }, show: ["HEALTH_ROLE", "HEALTH_SUPPLY_GAPS"] },
      { when: { question: "PRIMARY_OCCUPATION", operator: "equals", value: "carpenter" }, show: ["CARPENTRY_PRODUCTS", "CARPENTRY_TOOLS"] },
      { when: { question: "PRIMARY_OCCUPATION", operator: "equals", value: "student" }, show: ["YOUTH_TRAINING_INTEREST", "YOUTH_WORK_BARRIERS"] }
    ]
  }),
  questionnaire("AGRICULTURE_LIVESTOCK", "Agriculture & Livestock", "Understand farming activity, livestock, inputs, water access and constraints.", [
    question("FARMING_ACTIVITY", "Does this household engage in crop farming, livestock or both?", "single_choice", { options: ["crops", "livestock", "both", "neither"] }),
    question("MAIN_CROPS", "Which crops are commonly grown?", "long_text"),
    question("LIVESTOCK_TYPES", "Which livestock are kept, if any?", "multiple_choice", { options: ["cattle", "goats", "sheep", "poultry", "donkeys", "other", "none"] }),
    question("AGRICULTURE_CONSTRAINTS", "What are the main farming or livestock constraints?", "multiple_choice", { options: ["water", "land", "inputs", "equipment", "animal_health_services", "storage", "market_access", "labour", "other"] })
  ]),
  questionnaire("EDUCATION_LITERACY", "Education & Literacy", "Assess access to education, learning resources and adult learning opportunities.", [
    question("SCHOOL_ACCESS", "How accessible is the nearest suitable school?", "single_choice", { options: ["easy", "some_difficulty", "major_difficulty", "unsure"] }),
    question("EDUCATION_BARRIERS", "What are the main barriers to education in the community?", "multiple_choice", { options: ["distance", "cost", "learning_materials", "staffing", "disability_access", "attendance", "other"] }),
    question("ADULT_LEARNING_NEED", "Would adult literacy, numeracy or continuing education opportunities be useful?", "boolean"),
    question("LEARNING_PRIORITY", "Which learning improvements should be prioritised?", "long_text")
  ]),
  questionnaire("HEALTH_ACCESS", "Health Service Access", "Understand access to health services and referral transport without collecting diagnoses or clinical histories.", [
    question("HEALTH_FACILITY_ACCESS", "How easy is it to reach a health facility when needed?", "single_choice", { options: ["easy", "some_difficulty", "major_difficulty", "no_access", "prefer_not_to_say"] }),
    question("HEALTH_TRANSPORT", "What transport is usually available for urgent health visits?", "single_choice", { options: ["private_vehicle", "public_transport", "motorcycle", "walking", "community_arrangement", "none", "prefer_not_to_say"] }),
    question("HEALTH_SERVICE_GAPS", "Which general services are difficult to access?", "multiple_choice", { options: ["maternal_services", "child_services", "vaccination", "emergency_care", "medicines", "disability_support", "other", "prefer_not_to_say"] }),
    question("HEALTH_IMPROVEMENT", "What non-clinical improvements would help access to care?", "long_text")
  ]),
  questionnaire("YOUTH_SKILLS_EMPLOYMENT", "Youth Skills & Employment", "Understand youth training interests, employment opportunities and barriers.", [
    question("YOUTH_SKILLS_INTEREST", "Which skills areas interest you?", "multiple_choice", { options: ["construction", "agriculture", "digital", "business", "mechanics", "crafts", "care_services", "other"] }),
    question("YOUTH_TRAINING_ACCESS", "Have you had access to practical skills training?", "single_choice", { options: ["yes_recently", "yes_in_past", "no", "prefer_not_to_say"] }),
    question("YOUTH_WORK_BARRIERS", "What makes it difficult to find work or start an activity?", "multiple_choice", { options: ["training", "tools", "finance", "transport", "market_access", "information", "other"] }),
    question("YOUTH_OPPORTUNITY_IDEAS", "What local opportunities would you like explored?", "long_text")
  ]),
  questionnaire("WOMEN_ECONOMIC_PARTICIPATION", "Women's Economic Participation", "Understand opportunities and barriers for women's economic participation without collecting individual case details.", [
    question("WOMEN_ACTIVITY_TYPES", "Which types of economic activities are active or desired in the community?", "multiple_choice", { options: ["trading", "food_processing", "agriculture", "crafts", "services", "group_enterprise", "other"] }),
    question("WOMEN_MARKET_ACCESS", "What barriers affect access to markets or customers?", "multiple_choice", { options: ["transport", "workspace", "equipment", "finance", "storage", "training", "market_information", "other"] }),
    question("WOMEN_TRAINING_PRIORITY", "Which training or shared facilities would be most useful?", "long_text"),
    question("WOMEN_GROUP_PREFERENCE", "Would a voluntary group-based activity be of interest?", "boolean")
  ]),
  questionnaire("COMMUNITY_INFRASTRUCTURE", "Community Infrastructure", "Record the condition and service needs of shared community facilities.", [
    question("FACILITY_TYPES", "Which shared facilities are available?", "multiple_choice", { options: ["bantaba", "school", "health_post", "market", "water_point", "community_centre", "sports_ground", "other"] }),
    question("FACILITY_CONDITION", "How would you describe the general condition of the facilities used?", "single_choice", { options: ["good", "fair", "poor", "unsafe", "not_sure"] }),
    question("FACILITY_MAINTENANCE", "Which maintenance or accessibility improvements are needed?", "long_text"),
    question("FACILITY_PRIORITY", "Which facility should receive attention first, and why?", "long_text")
  ]),
  questionnaire("ROADS_TRANSPORT", "Roads & Transport", "Understand movement, road conditions, transport availability and seasonal access.", [
    question("ROAD_CONDITION", "How are the main access roads generally maintained?", "single_choice", { options: ["good", "fair", "poor", "seasonally_impassable", "unsure"] }),
    question("TRANSPORT_OPTIONS", "Which transport options are commonly available?", "multiple_choice", { options: ["car", "van", "motorcycle", "bicycle", "public_transport", "walking", "other"] }),
    question("SEASONAL_ACCESS", "Does access to important services become difficult in some seasons?", "boolean"),
    question("TRANSPORT_PRIORITY", "Which transport or road improvement would make the greatest difference?", "long_text")
  ]),
  questionnaire("ENERGY_CONNECTIVITY", "Energy & Connectivity", "Understand household and community access to energy, mobile coverage and internet.", [
    question("MAIN_ENERGY_SOURCE", "What is the main household energy source?", "single_choice", { options: ["grid_electricity", "solar", "generator", "battery", "wood_or_charcoal", "other"] }),
    question("ENERGY_RELIABILITY", "How reliable is the main energy source?", "single_choice", { options: ["reliable", "sometimes_unavailable", "frequently_unavailable", "no_access"] }),
    question("MOBILE_COVERAGE", "How reliable is mobile network coverage in the areas used most?", "single_choice", { options: ["good", "variable", "poor", "no_signal", "unsure"] }),
    question("DIGITAL_ACCESS_NEED", "What digital access or connectivity improvements would be useful?", "long_text")
  ]),
  questionnaire("ENVIRONMENT_FORESTRY", "Environment & Forestry", "Understand environmental conditions, tree cover, natural resource use and local conservation priorities.", [
    question("TREE_COVER_CHANGE", "Have you noticed changes in local tree cover in recent years?", "single_choice", { options: ["increased", "decreased", "no_major_change", "unsure"] }),
    question("ENVIRONMENTAL_PRESSURES", "Which environmental pressures are most noticeable?", "multiple_choice", { options: ["erosion", "tree_loss", "flooding", "drought", "soil_decline", "bush_fire", "waste", "other"] }),
    question("COMMUNITY_FORESTRY", "Are community tree-planting or forest-protection activities active?", "single_choice", { options: ["active", "planned", "not_active", "unsure"] }),
    question("ENVIRONMENT_PRIORITY", "Which environmental improvement should be prioritised?", "long_text")
  ]),
  questionnaire("WASTE_MANAGEMENT", "Waste Management", "Assess waste collection, disposal practices and environmental sanitation needs.", [
    question("WASTE_DISPOSAL_METHOD", "How is most household waste disposed of?", "single_choice", { options: ["communal_collection", "private_collection", "buried", "burned", "open_dumping", "other", "prefer_not_to_say"] }),
    question("WASTE_COLLECTION_ACCESS", "Is a regular waste collection or disposal service available?", "single_choice", { options: ["yes", "sometimes", "no", "unsure"] }),
    question("WASTE_TYPES", "Which waste types create the greatest local challenge?", "multiple_choice", { options: ["household", "plastic", "organic", "construction", "medical_service_waste", "other"] }),
    question("WASTE_IMPROVEMENT", "What practical waste-management improvement is most needed?", "long_text")
  ]),
  questionnaire("FOOD_SECURITY", "Food Security & Household Resilience", "Understand seasonal food availability and general resilience without asking for sensitive individual hardship histories.", [
    question("FOOD_AVAILABILITY_SEASON", "Are there times of year when food availability becomes more difficult?", "single_choice", { options: ["yes_regularly", "sometimes", "rarely", "never", "prefer_not_to_say"] }),
    question("FOOD_ACCESS_BARRIERS", "What factors most affect access to food?", "multiple_choice", { options: ["income", "prices", "harvest", "transport", "storage", "water", "market_supply", "other"] }),
    question("FOOD_STORAGE", "Are suitable food-storage facilities available?", "single_choice", { options: ["yes", "partly", "no", "unsure"] }),
    question("FOOD_RESILIENCE_PRIORITY", "What community-level action could improve food resilience?", "long_text")
  ]),
  questionnaire("LOCAL_BUSINESS_MARKETS", "Local Businesses & Markets", "Map local economic services, market access and enterprise constraints without collecting confidential accounts.", [
    question("BUSINESS_TYPES", "Which types of businesses or services operate locally?", "multiple_choice", { options: ["retail", "food", "construction", "transport", "repair", "agriculture", "hospitality", "other"] }),
    question("MARKET_ACCESS", "How easy is it for local businesses to reach customers and suppliers?", "single_choice", { options: ["easy", "some_difficulty", "major_difficulty", "unsure"] }),
    question("BUSINESS_CONSTRAINTS", "What are the main constraints facing local businesses?", "multiple_choice", { options: ["electricity", "water", "transport", "finance", "equipment", "skills", "storage", "market_size", "other"] }),
    question("BUSINESS_SUPPORT", "What shared services or support would strengthen local enterprise?", "long_text")
  ]),
  questionnaire("SOCIAL_SUPPORT_INCLUSION", "Social Support & Inclusion", "Identify general service gaps and accessibility needs without recording names, diagnoses or identifiable welfare cases.", [
    question("SUPPORT_SERVICE_AWARENESS", "Are community members generally aware of available support services?", "single_choice", { options: ["yes", "partly", "no", "unsure", "prefer_not_to_say"] }),
    question("ACCESSIBILITY_BARRIERS", "What barriers make it difficult to access community services?", "multiple_choice", { options: ["distance", "cost", "mobility", "communication", "documentation", "information", "social_barriers", "other", "prefer_not_to_say"] }),
    question("INCLUSION_IMPROVEMENT", "What changes would make community activities more inclusive?", "long_text"),
    question("SUPPORT_PRIORITY", "Which general support service needs attention?", "long_text")
  ]),
  questionnaire("COMMUNITY_REPRESENTATION", "Community Representation & Cohesion", "Understand voluntary community representation only where the VDC has approved a clear research purpose and safeguards.", [
    question("VOLUNTARY_GROUP_SELF_DESCRIPTION", "If relevant to this approved study, would you like to voluntarily describe a community group with which you identify?", "short_text", {
      sensitive: true,
      sensitivityReason: "Self-described group identity can reveal sensitive personal or religious affiliation. Enable only under a VDC-approved protocol with specific informed consent.",
      allowPreferNotToAnswer: true
    }),
    question("REPRESENTATION_CONCERNS", "Are there general barriers to fair participation or representation in community activities?", "long_text", {
      sensitive: true,
      sensitivityReason: "Responses may reveal sensitive community affiliation or social conflict. Enable only with a documented study purpose and restricted access.",
      allowPreferNotToAnswer: true
    }),
    question("COHESION_ACTIVITIES", "Which activities help strengthen cooperation across the community?", "multiple_choice", { options: ["community_work", "sports", "education", "cultural_activities", "dialogue", "shared_projects", "other"] })
  ], { activation: "requires_vdc_approval_and_specific_consent" }),
  questionnaire("COMMUNITY_PARTICIPATION", "Community Participation & Governance", "Understand participation in community decisions, meetings and development activities.", [
    question("PARTICIPATION_CHANNELS", "How do community members usually receive information about meetings or decisions?", "multiple_choice", { options: ["public_meeting", "notice", "phone", "community_leader", "group_representative", "other"] }),
    question("PARTICIPATION_BARRIERS", "What makes it difficult for people to participate?", "multiple_choice", { options: ["timing", "distance", "information", "care_responsibilities", "accessibility", "language", "other"] }),
    question("FEEDBACK_CHANNELS", "Are there clear ways for residents to submit feedback or concerns?", "single_choice", { options: ["yes", "partly", "no", "unsure"] }),
    question("GOVERNANCE_IMPROVEMENT", "What would improve transparency and participation?", "long_text")
  ]),
  questionnaire("DEVELOPMENT_PRIORITIES", "Development Priorities, Community Assets & Income-Generating Activities", "Collect community priorities, assess project ideas and document shared productive assets and enterprise opportunities.", [
    question("TOP_DEVELOPMENT_NEEDS", "Which development needs should receive priority?", "multiple_choice", { options: ["water", "education", "health_access", "roads", "electricity", "livelihoods", "environment", "youth", "other"] }),
    question("PROJECT_IDEA", "Describe one practical project that could address a priority.", "long_text"),
    question("EXPECTED_BENEFICIARIES", "Which groups or areas would benefit?", "long_text"),
    question("COMMUNITY_CONTRIBUTION", "What non-financial community contribution may be possible?", "multiple_choice", { options: ["labour", "local_materials", "land_access_subject_to_approval", "skills", "maintenance", "none_known", "other"] }),
    question("PRODUCTIVE_ASSETS", "Which shared productive assets or facilities are available?", "multiple_choice", { options: ["borehole", "solar_system", "market_stall", "agricultural_equipment", "community_building", "vehicle", "other", "none_known"] }),
    question("ASSET_USE", "How is the asset currently used or managed?", "long_text"),
    question("ASSET_MAINTENANCE", "What maintenance, ownership or management issues need attention?", "long_text"),
    question("ENTERPRISE_IDEA", "What income-generating activity could be explored using community assets?", "long_text")
  ])
];

const aggregateSafeQuestionCodes = new Set([
  "HOUSEHOLD_SIZE","AGE_UNDER_5_COUNT","AGE_5_TO_17_COUNT","AGE_18_TO_35_COUNT","AGE_36_TO_60_COUNT","AGE_60_PLUS_COUNT","RESIDENCE_DURATION",
  "MAIN_WATER_SOURCE","WATER_RELIABILITY","WATER_COLLECTION_TIME","SANITATION_TYPE",
  "DWELLING_TYPE","MAIN_WALL_MATERIAL","HOUSING_REPAIR_NEED","CONSTRUCTION_SKILL_ACCESS",
  "PRIMARY_OCCUPATION","WORK_FREQUENCY","FARMING_ACTIVITY","LIVESTOCK_TYPES","AGRICULTURE_CONSTRAINTS",
  "SCHOOL_ACCESS","EDUCATION_BARRIERS","ADULT_LEARNING_NEED","YOUTH_SKILLS_INTEREST","YOUTH_TRAINING_ACCESS","YOUTH_WORK_BARRIERS",
  "WOMEN_ACTIVITY_TYPES","WOMEN_MARKET_ACCESS","FACILITY_TYPES","FACILITY_CONDITION",
  "ROAD_CONDITION","TRANSPORT_OPTIONS","SEASONAL_ACCESS","MAIN_ENERGY_SOURCE","ENERGY_RELIABILITY","MOBILE_COVERAGE",
  "TREE_COVER_CHANGE","ENVIRONMENTAL_PRESSURES","COMMUNITY_FORESTRY","WASTE_DISPOSAL_METHOD","WASTE_COLLECTION_ACCESS","WASTE_TYPES",
  "FOOD_AVAILABILITY_SEASON","FOOD_ACCESS_BARRIERS","FOOD_STORAGE","BUSINESS_TYPES","MARKET_ACCESS","BUSINESS_CONSTRAINTS",
  "PARTICIPATION_CHANNELS","PARTICIPATION_BARRIERS","FEEDBACK_CHANNELS","TOP_DEVELOPMENT_NEEDS","COMMUNITY_CONTRIBUTION","PRODUCTIVE_ASSETS",
  "MASON_WORK_TYPE","MASON_TRAINING","MASON_DEMAND","FARM_LAND_ACCESS","FARM_WATER_ACCESS","TRADE_MARKET_ACCESS","TRADE_STORAGE","TEACHING_LEVEL"
]);

for (const form of RESEARCH_QUESTIONNAIRE_CATALOGUE) {
  for (const item of form.questions) {
    if (aggregateSafeQuestionCodes.has(item.code) && !item.sensitive) item.storageClassification = "aggregate_safe";
  }
}

export const ADAPTIVE_OCCUPATION_QUESTIONS = {
  mason: [
    question("MASON_WORK_TYPE", "Which construction work do you usually undertake?", "multiple_choice", { options: ["blockwork", "plastering", "concrete", "tiling", "roofing", "finishing", "other"] }),
    question("MASON_TRAINING", "How did you learn your trade?", "single_choice", { options: ["formal_training", "apprenticeship", "self_taught", "other"] }),
    question("MASON_MATERIALS", "Which construction materials are difficult to obtain locally?", "long_text"),
    question("MASON_TOOLS", "Which tools or equipment would improve your work?", "long_text"),
    question("MASON_SAFETY", "What worksite safety training or equipment is most needed?", "long_text"),
    question("MASON_DEMAND", "How would you describe demand for masonry services locally?", "single_choice", { options: ["high", "moderate", "low", "seasonal", "unsure"] })
  ],
  farmer: [
    question("FARM_CROPS", "Which crops do you mainly cultivate?", "long_text"),
    question("FARM_LAND_ACCESS", "How secure and reliable is access to farmland?", "single_choice", { options: ["secure", "seasonal", "limited", "no_access", "prefer_not_to_say"] }),
    question("FARM_WATER_ACCESS", "What irrigation or water access is available?", "multiple_choice", { options: ["rain_fed", "well", "borehole", "river", "irrigation_scheme", "none", "other"] }),
    question("FARM_INPUTS", "Which farm inputs or equipment are most difficult to access?", "long_text")
  ],
  trader: [
    question("TRADE_GOODS", "Which goods or services do you mainly trade?", "long_text"),
    question("TRADE_MARKET_ACCESS", "What limits access to markets or customers?", "multiple_choice", { options: ["transport", "supply", "storage", "market_space", "finance", "other"] }),
    question("TRADE_STORAGE", "What storage facilities are available for your goods?", "single_choice", { options: ["adequate", "limited", "none", "not_applicable"] })
  ],
  teacher: [
    question("TEACHING_LEVEL", "Which education level or learning area do you work in?", "single_choice", { options: ["early_childhood", "primary", "secondary", "adult_learning", "other"] }),
    question("TEACHING_RESOURCES", "Which teaching or learning resources are most needed?", "multiple_choice", { options: ["books", "classroom_space", "furniture", "digital_tools", "water_sanitation", "accessibility", "other"] })
  ],
  health_worker: [
    question("HEALTH_ROLE", "Which general service area do you support?", "single_choice", { options: ["community_health", "nursing", "midwifery", "pharmacy", "health_education", "other"] }),
    question("HEALTH_SUPPLY_GAPS", "Which non-identifying service resources are most difficult to access?", "long_text")
  ],
  carpenter: [
    question("CARPENTRY_PRODUCTS", "Which carpentry products or services do you provide?", "multiple_choice", { options: ["doors", "furniture", "roofing", "repairs", "frames", "other"] }),
    question("CARPENTRY_TOOLS", "Which tools, workshop space or training would improve your work?", "long_text")
  ],
  student: [
    question("YOUTH_TRAINING_INTEREST", "Which practical skills would you most like to learn?", "multiple_choice", { options: ["construction", "agriculture", "digital", "business", "mechanics", "crafts", "other"] }),
    question("YOUTH_WORK_BARRIERS", "What barriers may affect access to training or work?", "multiple_choice", { options: ["cost", "transport", "equipment", "information", "availability", "other"] })
  ]
};

for (const items of Object.values(ADAPTIVE_OCCUPATION_QUESTIONS ?? {})) {
  for (const item of items) {
    if (aggregateSafeQuestionCodes.has(item.code) && !item.sensitive) item.storageClassification = "aggregate_safe";
  }
}

export function validateResearchQuestionnaireCatalogue(catalogue = RESEARCH_QUESTIONNAIRE_CATALOGUE) {
  const errors = [];
  if (catalogue.length !== 20) errors.push("The base catalogue must contain exactly 20 questionnaires.");
  const questionnaireCodes = new Set();
  for (const form of catalogue) {
    if (questionnaireCodes.has(form.code)) errors.push("Duplicate questionnaire code: " + form.code);
    questionnaireCodes.add(form.code);
    const codes = new Set(form.questions.map(item => item.code));
    for (const item of form.questions) {
      if (item.sensitive && (item.required || !item.sensitivityReason || !item.allowPreferNotToAnswer
        || item.storageClassification !== "sensitive_encrypted")) {
        errors.push("Sensitive question must be optional, justified, skippable and separately encrypted: " + item.code);
      }
      if (item.required) errors.push("Default community templates must not force an answer: " + item.code);
      if (!["protected_encrypted", "sensitive_encrypted", "aggregate_safe"].includes(item.storageClassification)) {
        errors.push("Unsupported storage classification: " + item.code);
      }
      if (item.storageClassification === "aggregate_safe"
        && (item.sensitive || !["integer", "decimal", "boolean", "single_choice", "multiple_choice", "date"].includes(item.responseType))) {
        errors.push("Only non-sensitive structured questions may be aggregate-safe: " + item.code);
      }
      if (item.responseType === "single_choice" || item.responseType === "multiple_choice") {
        if (!item.options.length) errors.push("Choice question has no options: " + item.code);
      }
    }
    for (const branch of form.adaptiveBranches ?? []) {
      if (!codes.has(branch.when.question)) errors.push("Adaptive branch source question missing: " + form.code);
      const available = new Set([...codes, ...(ADAPTIVE_OCCUPATION_QUESTIONS[branch.when.value] ?? []).map(item => item.code)]);
      for (const code of branch.show) {
        if (!available.has(code) && !Object.values(ADAPTIVE_OCCUPATION_QUESTIONS).flat().some(item => item.code === code)) {
          errors.push("Adaptive branch target missing: " + code);
        }
      }
    }
  }
  return errors;
}


export function getQuestionsForAnswers(questionnaireCode, answers = {}) {
  const form = RESEARCH_QUESTIONNAIRE_CATALOGUE.find(item => item.code === questionnaireCode);
  if (!form) throw new RangeError("UNKNOWN_RESEARCH_QUESTIONNAIRE");
  const visible = [...form.questions];
  for (const branch of form.adaptiveBranches ?? []) {
    if (answers[branch.when.question] === branch.when.value) {
      const branchQuestions = ADAPTIVE_OCCUPATION_QUESTIONS[branch.when.value] ?? [];
      const byCode = new Map(branchQuestions.map(item => [item.code, item]));
      for (const code of branch.show) {
        const item = byCode.get(code);
        if (item) visible.push(item);
      }
    }
  }
  return visible;
}


function optionLabel(code) {
  return String(code).replace(/[_-]+/g, " ").replace(/\\b\\w/g, character => character.toUpperCase());
}

function draftQuestion(question, displayOrder, rules = []) {
  return {
    code: question.code,
    text: question.text,
    helpText: question.helpText ?? null,
    sectionCode: question.sectionCode ?? null,
    displayOrder,
    responseType: question.responseType,
    required: question.required === true,
    sensitive: question.sensitive === true,
    sensitivityReason: question.sensitivityReason ?? null,
    allowPreferNotToAnswer: question.allowPreferNotToAnswer !== false,
    storageClassification: question.storageClassification,
    validationRules: question.validationRules ?? {},
    options: (question.options ?? []).map((code, index) => ({
      code,
      label: optionLabel(code),
      displayOrder: index + 1
    })),
    rules
  };
}

export function buildQuestionnaireCreateArgs(vdcId, form, consentText, activationApproved = false) {
  if (typeof vdcId !== "string" || !vdcId.trim() || !form?.code
    || typeof consentText !== "string" || consentText.trim().length < 20) {
    throw new TypeError("QUESTIONNAIRE_CREATE_DETAILS_REQUIRED");
  }
  if (form.activation === "requires_vdc_approval_and_specific_consent" && activationApproved !== true) {
    throw new Error("VDC_APPROVAL_REQUIRED_FOR_THIS_QUESTIONNAIRE");
  }
  return {
    p_vdc_id: vdcId,
    p_questionnaire_code: form.code,
    p_title: form.title,
    p_category: form.category,
    p_description: form.purpose,
    p_consent_text: consentText.trim(),
    p_instrument_notes: "Draft template. VDC study approval and field-use checks are required before collection."
  };
}

export function buildQuestionnaireSaveDraftArgs(vdcId, versionId, form) {
  if (typeof vdcId !== "string" || !vdcId.trim()
    || typeof versionId !== "string" || !versionId.trim()
    || !form || !Array.isArray(form.questions)) {
    throw new TypeError("QUESTIONNAIRE_DRAFT_DETAILS_REQUIRED");
  }
  const questions = form.questions.map((item, index) => draftQuestion(item, index + 1));
  const codeSet = new Set(questions.map(item => item.code));
  for (const branch of form.adaptiveBranches ?? []) {
    const branchQuestions = ADAPTIVE_OCCUPATION_QUESTIONS[branch.when.value] ?? [];
    for (const code of branch.show) {
      const item = branchQuestions.find(candidate => candidate.code === code);
      if (!item || codeSet.has(code)) throw new Error("ADAPTIVE_QUESTION_CATALOGUE_INVALID");
      const rules = [{
        sourceQuestionCode: branch.when.question,
        ruleType: "show",
        operator: branch.when.operator,
        comparisonValue: branch.when.value
      }];
      questions.push(draftQuestion(item, questions.length + 1, rules));
      codeSet.add(code);
    }
  }
  return {
    p_vdc_id: vdcId,
    p_version_id: versionId,
    p_questions: questions
  };
}
