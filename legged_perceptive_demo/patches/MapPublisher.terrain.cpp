//
// Created by qiayuan on 23-2-4.
//

#include <grid_map_msgs/GridMap.h>
#include <ros/ros.h>
#include <tf2_ros/transform_listener.h>
#include <grid_map_ros/grid_map_ros.hpp>

#include <string>
#include <utility>
#include <vector>

using namespace grid_map;

int main(int argc, char** argv) {
  // Initialize node and publisher.
  ros::init(argc, argv, "map_publisher");
  ros::NodeHandle nh("~");
  ros::Publisher gridMapPublisher = nh.advertise<grid_map_msgs::GridMap>("/elevation_mapping/elevation_map_raw", 1, true);

  tf2_ros::Buffer buffer;
  tf2_ros::TransformListener transformListener(buffer);

  // Terrain selection: flat | step | plum | stairs  (~terrain parameter)
  std::string terrain = "plum";
  nh.param<std::string>("terrain", terrain, "plum");

  // Create grid map.
  GridMap map({"elevation"});
  map.setFrameId("odom");
  map.setGeometry(Length(10.0, 10.0), 0.03);
  map["elevation"].setConstant(0);

  const double kStepHeight = 0.10;
  auto setRect = [&](double x0, double x1, double y0, double y1, double height) {
    grid_map::Polygon polygon;
    polygon.setFrameId(map.getFrameId());
    polygon.addVertex(Position(x0, y1));
    polygon.addVertex(Position(x1, y1));
    polygon.addVertex(Position(x1, y0));
    polygon.addVertex(Position(x0, y0));
    for (grid_map::PolygonIterator iterator(map, polygon); !iterator.isPastEnd(); ++iterator) {
      map.at("elevation", *iterator) = height;
    }
  };

  ROS_INFO_STREAM("terrain: " << terrain);
  if (terrain == "flat") {
    // ground only
  } else if (terrain == "step") {
    setRect(0.5, 1.1, -0.5, 0.5, kStepHeight);
  } else if (terrain == "plum") {
    // Plum-blossom pillars (梅花桩): 0.32 x 0.32 m, alternating left/right.
    const double half = 0.16;
    const std::vector<std::pair<double, double>> pillars = {
        {0.55, 0.00}, {0.97, 0.12}, {1.39, -0.12}, {1.81, 0.12}, {2.23, -0.12}};
    for (const auto& p : pillars) {
      setRect(p.first - half, p.first + half, p.second - half, p.second + half, kStepHeight);
    }
  } else if (terrain == "stairs") {
    // Author-style multi-level terrain: four 0.10 m tiers (0.5 m deep, 1.6 m
    // wide) followed by a 2.0 x 2.0 m platform at 0.40 m.
    for (int i = 0; i < 4; ++i) {
      const double x0 = 0.5 + i * 0.5;
      setRect(x0, x0 + 0.5, -0.8, 0.8, kStepHeight * (i + 1));
    }
    setRect(2.5, 4.5, -1.0, 1.0, 4.0 * kStepHeight);
  } else {
    ROS_WARN_STREAM("Unknown terrain '" << terrain << "', using flat. "
                    "Available: flat, step, plum, stairs");
  }

  ros::Rate rate(3.0);
  while (nh.ok()) {
    // Add data to grid map.
    ros::Time time = ros::Time::now();

    try {
      geometry_msgs::TransformStamped tran = buffer.lookupTransform("odom", "base", ros::Time(0));
      map.move(Position(tran.transform.translation.x, tran.transform.translation.y));
    } catch (tf2::TransformException& ex) {
      ROS_WARN("Failure %s\n", ex.what());
    }

    // Publish grid map.
    map.setTimestamp(time.toNSec());
    grid_map_msgs::GridMap message;
    GridMapRosConverter::toMessage(map, message);
    gridMapPublisher.publish(message);

    rate.sleep();
  }

  return 0;
}
