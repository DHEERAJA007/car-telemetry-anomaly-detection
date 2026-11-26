"""Render the project-authored demo care guide to a PDF in data/manuals/.

This is an illustrative document written for the AutoMind AI prototype so the
RAG pipeline can be demonstrated end to end. It is NOT a manufacturer manual.
Replace or supplement it with real, licensed manuals for your vehicle.

Usage (from backend/):  python rag/build_demo_manual.py
Requires: reportlab (only needed for this script)
"""
from pathlib import Path

from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet
from reportlab.platypus import PageBreak, Paragraph, SimpleDocTemplate, Spacer

OUTPUT = Path(__file__).resolve().parents[1] / "data" / "manuals" / "automind_demo_care_guide.pdf"

TITLE = "AutoMind Demo Vehicle Care Guide"
NOTICE = ("Illustrative reference written for the AutoMind AI student prototype. "
          "Not a manufacturer manual. Always follow the official handbook for a real vehicle.")

# One list entry per PDF page: (heading, [paragraphs]).
PAGES = [
    ("1. Engine cooling system", [
        "The engine normally runs with a coolant temperature between 85 and 100 degrees Celsius "
        "once warm. A cold engine starts near ambient temperature and warms up over the first "
        "few minutes of driving.",
        "If the coolant temperature rises above 105 degrees Celsius, reduce load on the engine: "
        "slow down, avoid steep climbs and switch off the air conditioning. Above 115 degrees "
        "Celsius, stop the vehicle safely as soon as possible and switch off the engine.",
        "Never open the coolant reservoir or radiator cap while the engine is hot. Pressurised "
        "coolant can cause serious burns. Wait at least 30 minutes for the engine to cool.",
        "Common causes of overheating include a low coolant level, a leaking hose, a failed "
        "radiator fan, a stuck thermostat or a blocked radiator. Check the coolant level when "
        "the engine is cold and look for puddles or wet hoses.",
        "Replace the coolant every 4 years or 60,000 km, whichever comes first, using the "
        "coolant type specified for the vehicle.",
    ]),
    ("2. Tyres and tyre pressure", [
        "The recommended cold tyre pressure for the demo vehicle is 33 psi front and rear. "
        "Check pressures at least once a month and before long journeys, with the tyres cold.",
        "A pressure below 28 psi is considered low. Low pressure increases fuel consumption, "
        "wears the tyre shoulders and reduces grip, especially in wet conditions. Below 22 psi "
        "the tyre may be damaged; drive slowly to a safe place and inspect it or fit the spare.",
        "A tyre that loses pressure repeatedly may have a puncture, a damaged valve or a leaking "
        "rim seal. Have it inspected by a tyre specialist.",
        "Rotate the tyres every 10,000 km to even out wear. Replace tyres when the tread depth "
        "reaches 3 mm; the legal minimum in many countries is 1.6 mm.",
    ]),
    ("3. Battery and charging system", [
        "With the engine off, a healthy 12 volt battery rests at about 12.4 to 12.7 volts. "
        "With the engine running, the alternator should hold the system between 13.5 and "
        "14.5 volts.",
        "A running voltage below 12 volts means the battery is not being charged. Possible "
        "causes include a slipping or broken alternator belt, a failed alternator, or corroded "
        "battery terminals. Electrical loads will drain the battery and the engine may stall.",
        "A running voltage above 15 volts indicates over-charging, usually from a faulty voltage "
        "regulator. Over-charging can boil the battery electrolyte and damage electronics; have "
        "the charging system tested promptly.",
        "Test the battery every year after it is three years old. Keep the terminals clean and "
        "tight.",
    ]),
    ("4. Engine speed and drivetrain", [
        "The engine red line on the demo vehicle is 6,500 rpm. Sustained operation above "
        "6,000 rpm increases wear and should be avoided; change up a gear earlier.",
        "If engine speed rises sharply without a matching increase in road speed, the clutch "
        "may be slipping or, on an automatic, the transmission may be slipping. Clutch slip is "
        "often noticed when accelerating hard in a high gear. Have the clutch or transmission "
        "inspected.",
        "If the speedometer shows a high road speed while the engine speed stays at idle, the "
        "vehicle speed sensor or engine speed sensor may be giving a false reading. Do not rely "
        "on the affected gauge until it has been checked.",
    ]),
    ("5. Service schedule", [
        "Engine oil and oil filter: replace every 12 months or 15,000 km, whichever comes first.",
        "Air filter: inspect every 15,000 km and replace every 30,000 km, more often in dusty "
        "conditions.",
        "Brake fluid: replace every 2 years. Brake pads and discs: inspect at every service.",
        "Coolant: replace every 4 years or 60,000 km. Spark plugs: replace every 60,000 km.",
        "Keep a record of every service with the date, odometer reading and work carried out. "
        "A complete service history helps diagnose recurring faults.",
    ]),
    ("6. Responding to dashboard alerts", [
        "A red alert means stop safely as soon as possible. An amber or yellow alert means the "
        "vehicle can usually be driven carefully to a garage, but the cause should be checked "
        "soon.",
        "An alert produced by the AutoMind anomaly model means the combination of sensor values "
        "is unusual compared with normal driving. It does not identify the exact fault. Check "
        "the individual readings and the rule-based alerts, and consult a qualified technician.",
        "After acknowledging an alert, keep monitoring the related reading. An alert that "
        "returns repeatedly indicates a persistent problem.",
    ]),
]


def build(output=OUTPUT):
    styles = getSampleStyleSheet()
    story = []
    for i, (heading, paragraphs) in enumerate(PAGES):
        if i:
            story.append(PageBreak())
        story.append(Paragraph(TITLE, styles["Title"]))
        story.append(Paragraph(f"<i>{NOTICE}</i>", styles["Italic"]))
        story.append(Spacer(1, 12))
        story.append(Paragraph(heading, styles["Heading2"]))
        for text in paragraphs:
            story.append(Paragraph(text, styles["BodyText"]))
            story.append(Spacer(1, 6))
    output.parent.mkdir(parents=True, exist_ok=True)
    SimpleDocTemplate(str(output), pagesize=A4, title=TITLE).build(story)
    return output


if __name__ == "__main__":
    print(f"Wrote {build()}")
