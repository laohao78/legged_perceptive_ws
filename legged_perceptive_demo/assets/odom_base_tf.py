#!/usr/bin/env python3
"""Publish odom->base TF from the controller's own /odom estimate.

legged_estimation already publishes /pose and /odom at 200 Hz; elevation_mapping
consumes /pose.  Broadcasting TF from the same estimate keeps RViz, the
elevation map and the controller in one consistent frame.  Do NOT publish /pose
here: the controller owns that topic.
"""
import rospy
import tf2_ros
import geometry_msgs.msg as gm
from nav_msgs.msg import Odometry


def main():
    rospy.init_node('odom_base_tf')
    br = tf2_ros.TransformBroadcaster()

    def cb(msg):
        p = msg.pose.pose.position
        q = msg.pose.pose.orientation
        t = gm.TransformStamped()
        t.header.stamp = msg.header.stamp
        t.header.frame_id = msg.header.frame_id or 'odom'
        t.child_frame_id = 'base'
        t.transform.translation.x = p.x
        t.transform.translation.y = p.y
        t.transform.translation.z = p.z
        t.transform.rotation = q
        br.sendTransform(t)

    rospy.Subscriber('/odom', Odometry, cb)
    rospy.spin()


if __name__ == '__main__':
    main()
