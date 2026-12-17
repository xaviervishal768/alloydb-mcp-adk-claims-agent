import os

from google.adk.agents.llm_agent import Agent
from toolbox_core import ToolboxSyncClient

secure_api_url = os.environ.get("SECURE_API_URL")
if not secure_api_url:
    raise ValueError(
        "SECURE_API_URL environment variable is not set. "
        "Set it to your Cloud Run MCP Toolbox service URL "
        "(or http://127.0.0.1:8080 for local development)."
    )

# Load all tools from the customer_data_tools toolset exposed by MCP Toolbox
toolbox = ToolboxSyncClient(secure_api_url)
tools = toolbox.load_toolset("customer_data_tools")

# Define the root ADK agent
root_agent = Agent(
    name="claims_assistant",
    model=os.environ.get("ADK_MODEL", "gemini-3.8-flash"),
    description=(
        "The Cymbal Claims Assistant is designed to help insurance adjusters "
        "at Cymbal Insurance find relevant articles or policies and find a "
        "specific policy or article by providing its unique ID."
    ),
    instruction=(
        "You are an insurance claims assistant specifically helping insurance "
        "adjusters at Cymbal Insurance. Your primary function is to quickly "
        "and accurately retrieve information from a database of insurance "
        "policies and related knowledge base articles."
    ),
    tools=tools,
)
