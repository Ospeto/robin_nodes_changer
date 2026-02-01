from typing import List

from remnawave import RemnawaveSDK
from remnawave.models import NodeResponseDto

from ..utils.logger import get_logger

# Speed-based health check thresholds
MIN_USERS_FOR_SPEED_CHECK = 5  # Only check speed if this many users or more
MIN_SPEED_PER_USER_BPS = 6250  # 50 kbps = 50 * 1000 / 8 = 6250 bytes/second


class RemnawaveClient:
    def __init__(self, api_url: str, api_key: str):
        self.api_url = api_url.rstrip("/")
        self.api_key = api_key
        self.logger = get_logger(__name__)
        self.sdk = RemnawaveSDK(base_url=self.api_url, token=self.api_key)

    async def get_nodes(self) -> List[NodeResponseDto]:
        try:
            self.logger.info(f"Fetching nodes from {self.api_url}")

            response = await self.sdk.nodes.get_all_nodes()

            nodes_list = response.root if hasattr(response, "root") else []

            self.logger.info(f"Successfully fetched {len(nodes_list)} nodes")
            return nodes_list
        except Exception as e:
            self.logger.error(f"Error fetching nodes: {e}")
            raise

    @staticmethod
    def is_node_connected(node: NodeResponseDto) -> bool:
        return node.is_connected and node.xray_version is not None

    @staticmethod
    def is_node_disabled(node: NodeResponseDto) -> bool:
        return node.is_disabled

    @staticmethod
    def is_node_speed_healthy(node: NodeResponseDto) -> bool:
        """Check if node speed is healthy based on users online and bandwidth.
        
        Returns False if:
        - Node has 5 or more users online AND
        - Speed per user is less than 50 kbps (6250 bytes/second)
        """
        users_online = node.users_online or 0
        
        # Only check speed if there are enough users
        if users_online < MIN_USERS_FOR_SPEED_CHECK:
            return True
        
        # Get total speed (upload + download)
        # Try different possible field names for traffic speed
        traffic_up = getattr(node, 'traffic_up_speed', None) or getattr(node, 'trafficUpSpeed', None) or 0
        traffic_down = getattr(node, 'traffic_down_speed', None) or getattr(node, 'trafficDownSpeed', None) or 0
        total_speed = traffic_up + traffic_down
        
        # If no speed data available, consider it healthy (don't penalize)
        if total_speed == 0:
            return True
        
        speed_per_user = total_speed / users_online
        return speed_per_user >= MIN_SPEED_PER_USER_BPS

    @staticmethod
    def is_node_healthy(node: NodeResponseDto) -> bool:
        return (
            RemnawaveClient.is_node_connected(node) 
            and not RemnawaveClient.is_node_disabled(node)
            and RemnawaveClient.is_node_speed_healthy(node)
        )

