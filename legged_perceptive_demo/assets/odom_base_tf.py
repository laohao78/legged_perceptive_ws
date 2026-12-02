#!/usr/bin/env python3
import rospy
import tf2_ros
import geometry_msgs.msg as gm
from gazebo_msgs.msg import ModelStates


def main():
    rospy.init_node('odom_base_tf')
    br = tf2_ros.TransformBroadcaster()

    def cb(msg):
        if 'a1' not in msg.name:
            return
        i = msg.name.index('a1')
        p = msg.pose[i].position
        q = msg.pose[i].orientation
        t = gm.TransformStamped()
        t.header.stamp = rospy.Time.now()
        t.header.frame_id = 'odom'
        t.child_frame_id = 'base'
        t.transform.translation.x = p.x
        t.transform.translation.y = p.y
        t.transform.translation.z = p.z
        t.transform.rotation.x = q.x
        t.transform.rotation.y = q.y
        t.transform.rotation.z = q.z
        t.transform.rotation.w = q.w
        br.sendTransform(t)

    rospy.Subscriber('/gazebo/model_states', ModelStates, cb)
    rospy.spin()


if __name__ == '__main__':
    main()
